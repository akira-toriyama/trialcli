// Command trialcli: Count the words of each input line.
//
// All logic lives under internal/; main only maps the CLI's resolved exit code
// to the process.
package main

import (
	"os"

	"github.com/akira-toriyama/trialcli/internal/cli"
)

func main() {
	os.Exit(cli.Execute())
}
