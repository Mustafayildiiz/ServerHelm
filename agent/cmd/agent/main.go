// Command agent is the ServerHelm server agent.
package main

import (
	"fmt"
	"io"
	"os"
)

// version is overridden at build time with -ldflags "-X main.version=...".
var version = "dev"

func main() {
	os.Exit(run(os.Args[1:], os.Stdout, os.Stderr))
}

func run(args []string, stdout, stderr io.Writer) int {
	if len(args) == 1 && args[0] == "version" {
		fmt.Fprintf(stdout, "serverhelm-agent %s\n", version)
		return 0
	}
	fmt.Fprintln(stderr, "usage: serverhelm-agent version")
	return 2
}
