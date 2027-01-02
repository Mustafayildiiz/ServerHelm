// Package policy holds a test that keeps forbidden calls out of the agent.
package policy

import (
	"fmt"
	"go/ast"
	"go/parser"
	"go/token"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"
)

const moduleRoot = "../.."

// The agent must not be able to start programs (docs/03-mimari.md). These parts
// of gopsutil do it on Linux.
var forbiddenImports = []string{
	"os/exec", "golang.org/x/sys/execabs", "plugin", "C",
	"github.com/shirou/gopsutil/v4/docker", "github.com/shirou/gopsutil/v4/host",
	"github.com/creack/pty",
}

// The terminal program is not the agent (docs/20-terminal.md). Only these folders may
// start programs, and no other program may depend on them.
var terminalOnly = []string{"cmd/terminal", "internal/shell"}

var forbiddenCalls = map[string][]string{
	"os":      {"StartProcess"},
	"syscall": {"Exec", "ForkExec", "StartProcess"},
	// The session bus of D-Bus is started on demand; that of the system is not.
	"github.com/godbus/dbus/v5": {"ConnectSessionBus", "SessionBus", "SessionBusPrivate", "SessionBusPrivateHandler", "SessionBusPrivateNoAutoStartup"},
}

// Time is read and waited for through package clock, tests never sleep.
var forbiddenTimeCalls = map[string][]string{
	"time": {"Now", "Since", "Until", "Sleep"},
}

// check returns the forbidden imports and calls in one source file. Build tags
// do not matter, because the file is only parsed.
func check(name string, source []byte) ([]string, error) {
	fset := token.NewFileSet()
	file, err := parser.ParseFile(fset, name, source, parser.SkipObjectResolution)
	if err != nil {
		return nil, err
	}

	var problems []string
	report := func(pos token.Pos, what string) {
		problems = append(problems, fmt.Sprintf("%s: %s is forbidden", fset.Position(pos), what))
	}

	var imports []string
	var calls []map[string][]string
	if !slices.Contains(terminalOnly, path.Dir(name)) {
		imports, calls = forbiddenImports, append(calls, forbiddenCalls)
	}
	if path.Dir(name) != "internal/clock" {
		calls = append(calls, forbiddenTimeCalls)
	}
	forbiddenNames := make(map[string][]string) // local package name → functions
	for _, spec := range file.Imports {
		imported, err := strconv.Unquote(spec.Path.Value)
		if err != nil {
			return nil, err
		}
		if slices.Contains(imports, imported) {
			report(spec.Pos(), "import of "+imported)
		}
		for _, c := range calls {
			names, ok := c[imported]
			if !ok {
				continue
			}
			local := path.Base(strings.TrimSuffix(imported, "/v5"))
			if spec.Name != nil {
				local = spec.Name.Name
			}
			if local == "." {
				report(spec.Pos(), "dot import of "+imported)
			}
			forbiddenNames[local] = names
		}
	}
	ast.Inspect(file, func(n ast.Node) bool {
		if sel, ok := n.(*ast.SelectorExpr); ok {
			if pkg, ok := sel.X.(*ast.Ident); ok && slices.Contains(forbiddenNames[pkg.Name], sel.Sel.Name) {
				report(sel.Pos(), pkg.Name+"."+sel.Sel.Name)
			}
		}
		return true
	})
	return problems, nil
}

func TestAgentSourceFollowsPolicy(t *testing.T) {
	files := 0
	err := fs.WalkDir(os.DirFS(moduleRoot), ".", func(name string, d fs.DirEntry, err error) error {
		if err != nil || d.IsDir() || !strings.HasSuffix(name, ".go") {
			return err
		}
		files++
		source, err := os.ReadFile(filepath.Join(moduleRoot, filepath.FromSlash(name)))
		if err != nil {
			return err
		}
		problems, err := check(name, source)
		if err != nil {
			return err
		}
		for _, p := range problems {
			t.Error(p)
		}
		return nil
	})
	if err != nil {
		t.Fatal(err)
	}
	// Guards against a wrong moduleRoot, which would make the test pass always.
	if _, err := os.Stat(filepath.Join(moduleRoot, "go.mod")); err != nil || files < 10 {
		t.Fatalf("module root was not scanned: %d files, %v", files, err)
	}
}

// reach returns every folder of the module that the program in dir is built from.
func reach(t *testing.T, root fs.FS, module, dir string) []string {
	t.Helper()
	found := []string{dir}
	for i := 0; i < len(found); i++ {
		files, err := fs.Glob(root, found[i]+"/*.go")
		if err != nil || len(files) == 0 {
			t.Fatalf("no source in %s: %v", found[i], err)
		}
		for _, name := range files {
			source, err := fs.ReadFile(root, name)
			if err != nil {
				t.Fatal(err)
			}
			file, err := parser.ParseFile(token.NewFileSet(), name, source, parser.ImportsOnly)
			if err != nil {
				t.Fatal(err)
			}
			for _, spec := range file.Imports {
				imported, ok := strings.CutPrefix(strings.Trim(spec.Path.Value, `"`), module+"/")
				if ok && !slices.Contains(found, imported) {
					found = append(found, imported)
				}
			}
		}
	}
	return found
}

func TestOnlyTheTerminalCanStartPrograms(t *testing.T) {
	const module = "github.com/Mustafayildiiz/ServerHelm/agent"
	root := os.DirFS(moduleRoot)
	for program, want := range map[string]bool{"cmd/agent": false, "cmd/agent-sim": false, "cmd/terminal": true} {
		folders := reach(t, root, module, program)
		if got := slices.Contains(folders, "internal/shell"); got != want || len(folders) < 5 {
			t.Errorf("%s uses internal/shell: %v, want %v; folders %v", program, got, want, folders)
		}
	}
}

func TestCheckFindsViolations(t *testing.T) {
	tests := []struct {
		name, file, source string
		want               int
	}{
		{"import", "internal/x/x.go", `import "os/exec"; var _ = exec.Command`, 1},
		{"renamed import", "internal/x/x.go", `import run "os/exec"; var _ = run.Command`, 1},
		{"blank import", "internal/x/x.go", `import _ "os/exec"`, 1},
		{"test file", "internal/x/x_test.go", `import "os/exec"; var _ = exec.Command`, 1},
		{"other system", "internal/x/x_linux.go", `import "os/exec"; var _ = exec.Command`, 1},
		{"library", "internal/x/x.go", `import "github.com/shirou/gopsutil/v4/host"; var _ = host.Info`, 1},
		{"start process", "cmd/agent/x.go", `import "os"; var _ = os.StartProcess`, 1},
		{"renamed syscall", "cmd/agent/x.go", `import s "syscall"; var _, _ = s.Exec, s.ForkExec`, 2},
		{"dot import", "cmd/agent/x.go", `import . "syscall"; var _ = Exec`, 1},
		{"time", "cmd/agent/x.go", `import "time"; var _, _ = time.Now, time.Sleep`, 2},
		{"time in clock", "internal/clock/clock.go", `import "time"; var _ = time.Now`, 0},
		{"shell", "internal/shell/x.go", `import "os/exec"; var _ = exec.Command`, 0},
		{"time in shell", "internal/shell/x.go", `import "time"; var _ = time.Now`, 1},
		{"terminal", "cmd/agent/x.go", `import "github.com/creack/pty"; var _ = pty.Start`, 1},
		{"session bus", "internal/x/x.go", `import "github.com/godbus/dbus/v5"; var _ = dbus.SessionBus`, 1},
		{"system bus", "internal/x/x.go", `import "github.com/godbus/dbus/v5"; var _ = dbus.ConnectSystemBus`, 0},
		{"exec in clock", "internal/clock/clock.go", `import "os/exec"; var _ = exec.Command`, 1},
		{"allowed", "cmd/agent/x.go", `import ("os"; "time"); var _, _ = os.Open, time.Second`, 0},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			problems, err := check(tt.file, []byte("package x\n"+tt.source))
			if err != nil {
				t.Fatal(err)
			}
			if len(problems) != tt.want {
				t.Errorf("problems = %v, want %d", problems, tt.want)
			}
		})
	}
}
