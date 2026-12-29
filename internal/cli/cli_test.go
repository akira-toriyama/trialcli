package cli

import (
	"bytes"
	"errors"
	"fmt"
	"strings"
	"testing"

	"github.com/akira-toriyama/trialcli/internal/version"
)

func TestExecute_Payload(t *testing.T) {
	cases := []struct {
		name string
		args []string
		want string // how stdout begins
	}{
		{"--help", []string{"--help"}, "trialcli: "},
		{"-h", []string{"-h"}, "trialcli: "},
		{"--version", []string{"--version"}, "trialcli " + version.Version},
		{"-v", []string{"-v"}, "trialcli " + version.Version},
		{"version", []string{"version"}, "trialcli " + version.Version},
		{"--help wins over --version", []string{"--version", "--help"}, "trialcli: "},
		{"--help wins over an unknown argument", []string{"input", "--help"}, "trialcli: "},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			var stdout, stderr bytes.Buffer
			if got := execute(c.args, &stdout, &stderr); got != codeOK {
				t.Fatalf("exit code = %d, want %d (stderr: %q)", got, codeOK, stderr.String())
			}
			if !strings.HasPrefix(stdout.String(), c.want) {
				t.Errorf("stdout = %q, want it to begin with %q", stdout.String(), c.want)
			}
			if stderr.Len() != 0 {
				t.Errorf("stderr = %q, want empty", stderr.String())
			}
		})
	}
}

// The whole line is compared, because its keys, their order and the newline at
// its end are what a caller parses.
func TestExecute_Errors(t *testing.T) {
	cases := []struct {
		name string
		args []string
		want string
	}{
		{
			"no argument", nil,
			`{"error":{"kind":"usage","retryable":false,"exit":2,"message":"trialcli needs an argument: it takes --help and --version","hint":"trialcli --help"}}` + "\n",
		},
		{
			"an unknown argument is quoted as it was typed", []string{"--<yaml>"},
			`{"error":{"kind":"usage","retryable":false,"exit":2,"message":"trialcli does not know the argument '--<yaml>': it takes --help and --version","hint":"trialcli --help"}}` + "\n",
		},
		{
			"the first unknown argument is the one named", []string{"", "input"},
			`{"error":{"kind":"usage","retryable":false,"exit":2,"message":"trialcli does not know the argument '': it takes --help and --version","hint":"trialcli --help"}}` + "\n",
		},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			var stdout, stderr bytes.Buffer
			if got := execute(c.args, &stdout, &stderr); got != codeRejected {
				t.Errorf("exit code = %d, want %d", got, codeRejected)
			}
			if stderr.String() != c.want {
				t.Errorf("stderr = %q, want %q", stderr.String(), c.want)
			}
			if stdout.Len() != 0 {
				t.Errorf("stdout = %q, want empty", stdout.String())
			}
		})
	}
}

type failingWriter struct{}

func (failingWriter) Write([]byte) (int, error) { return 0, errors.New("closed pipe") }

// Output that cannot be written is an I/O failure, not a mistake in the
// arguments.
func TestExecute_WriteFailureIsInternal(t *testing.T) {
	var stderr bytes.Buffer
	if got := execute([]string{"--version"}, failingWriter{}, &stderr); got != codeInternal {
		t.Errorf("exit code = %d, want %d", got, codeInternal)
	}
	want := `{"error":{"kind":"internal","retryable":false,"exit":3,"message":"write: closed pipe"}}` + "\n"
	if stderr.String() != want {
		t.Errorf("stderr = %q, want %q", stderr.String(), want)
	}
}

// --help is where the exit codes and the kinds are written down, so each must
// be there beside its meaning.
func TestExecute_HelpDocumentsTheContract(t *testing.T) {
	var stdout, stderr bytes.Buffer
	if got := execute([]string{"--help"}, &stdout, &stderr); got != codeOK {
		t.Fatalf("exit code = %d, want %d (stderr: %q)", got, codeOK, stderr.String())
	}
	for _, want := range []string{
		fmt.Sprintf("  %d  ok\n", codeOK),
		fmt.Sprintf("  %d  trialcli cannot run these arguments\n", codeRejected),
		fmt.Sprintf("  %d  internal or I/O error\n", codeInternal),
		"    usage       the command line is wrong\n",
		"    internal    a defect in trialcli",
	} {
		if !strings.Contains(stdout.String(), want) {
			t.Errorf("--help does not document %q:\n%s", want, stdout.String())
		}
	}
}
