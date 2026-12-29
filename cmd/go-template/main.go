// Command go-template: A command-line tool that does nothing yet.
//
// All logic lives under internal/; main only maps the CLI's resolved exit code
// to the process.
package main

import (
	"os"

	"github.com/akira-toriyama/go-template/internal/cli"
)

func main() {
	os.Exit(cli.Execute())
}
