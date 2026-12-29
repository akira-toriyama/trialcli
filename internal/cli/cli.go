// Package cli is go-template's command-line adapter: it reads the arguments,
// writes the payload to stdout and errors to stderr, and maps the outcome to
// the exit-code contract. main is just os.Exit(cli.Execute()).
//
// The arguments are parsed by hand because the shipped binary has no
// dependencies, so there is no CLI framework here.
package cli

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"

	"github.com/akira-toriyama/go-template/internal/version"
)

// go-template's exit-code contract. `go-template --help` prints it: usage takes
// the codes from these constants, so the help cannot drift from them.
const (
	codeOK = 0
	// codeRejected: go-template cannot run these arguments. Running the same
	// command again fails the same way; the caller changes them.
	codeRejected = 2
	// codeInternal: go-template itself failed, or stdout could not be written.
	// Nothing the caller wrote is at fault.
	codeInternal = 3
)

// kind is the class of an error: the field a caller branches on. The names are
// quern's where the two tools mean the same thing, so that a caller that knows
// one tool reads the other.
type kind string

const (
	kindUsage    kind = "usage"
	kindInternal kind = "internal"
)

var usage = fmt.Sprintf(`go-template: A command-line tool that does nothing yet.

Usage:
  go-template --help
  go-template --version

Flags:
  -h, --help      Print this help
  -v, --version   Print the build identity on one line

Errors:
  An error is one line of JSON on stderr, and stdout stays empty:

    {"error":{"kind":"%s","retryable":false,"exit":%d,"message":"..."}}

  Branch on "kind". "hint" is what to type next, and is present when go-template
  knows it. The kinds:
    %-10s  the command line is wrong
    %-10s  a defect in go-template, or a failed write

Exit codes:
  %d  ok
  %d  go-template cannot run these arguments
  %d  internal or I/O error
`, kindUsage, codeRejected,
	kindUsage, kindInternal,
	codeOK, codeRejected, codeInternal)

// cliError is an error that is classified where it is understood. An error of
// any other type that reaches execute is internal, never the caller's mistake.
type cliError struct {
	kind    kind
	message string
	// hint is the next command to type, or "" when there is none.
	hint string
}

func (e *cliError) Error() string { return e.message }

// Execute runs go-template on the process streams and returns its exit code. The
// body is execute, which takes the streams as parameters so the exit-code
// mapping is testable without swapping os.*.
func Execute() int {
	return execute(os.Args[1:], os.Stdout, os.Stderr)
}

func execute(args []string, stdout, stderr io.Writer) int {
	err := run(args, stdout)
	if err == nil {
		return codeOK
	}
	ce, ok := errors.AsType[*cliError](err)
	if !ok {
		ce = &cliError{kind: kindInternal, message: err.Error()}
	}
	code := codeRejected
	if ce.kind == kindInternal {
		code = codeInternal
	}
	writeError(stderr, errorBody{Kind: ce.kind, Exit: code, Message: ce.message, Hint: ce.hint})
	return code
}

// run answers the arguments. A flag can be anywhere, and --help wins, then
// --version, then the first argument that go-template does not know.
func run(args []string, stdout io.Writer) error {
	var help, showVersion bool
	var unknown []string
	for _, arg := range args {
		switch arg {
		case "-h", "--help":
			help = true
		case "-v", "--version":
			showVersion = true
		default:
			unknown = append(unknown, arg)
		}
	}
	switch {
	case help:
		return write(stdout, usage)
	case showVersion:
		return write(stdout, "go-template "+version.Get().Human()+"\n")
	case len(unknown) > 0:
		return &cliError{
			kind:    kindUsage,
			message: fmt.Sprintf("go-template does not know the argument '%s': it takes --help and --version", unknown[0]),
			hint:    "go-template --help",
		}
	}
	return &cliError{
		kind:    kindUsage,
		message: "go-template needs an argument: it takes --help and --version",
		hint:    "go-template --help",
	}
}

func write(stdout io.Writer, payload string) error {
	if _, err := io.WriteString(stdout, payload); err != nil {
		return fmt.Errorf("write: %w", err)
	}
	return nil
}

// errorBody is the value of "error" in the one line of JSON an error is on
// stderr. Its keys and their order are those of quern's and furrow's errors.
type errorBody struct {
	Kind kind `json:"kind"`
	// Retryable is always false: the same arguments get the same answer. It is
	// printed, not left out, because a caller asks "retry?" of every failure.
	Retryable bool   `json:"retryable"`
	Exit      int    `json:"exit"`
	Message   string `json:"message"`
	Hint      string `json:"hint,omitempty"`
}

// writeError prints the error as one line of JSON. <, > and & stay as they are:
// the line can quote an argument, and \u003c in place of < would hide it.
func writeError(w io.Writer, body errorBody) {
	var line bytes.Buffer
	enc := json.NewEncoder(&line)
	enc.SetEscapeHTML(false)
	if err := enc.Encode(struct {
		Error errorBody `json:"error"`
	}{body}); err != nil {
		// errorBody holds only strings, a number and a boolean, which always
		// encode.
		fmt.Fprintf(w, "go-template: %v\n", err)
		return
	}
	fmt.Fprint(w, line.String())
}
