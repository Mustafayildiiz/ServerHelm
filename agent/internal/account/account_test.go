package account

import (
	"slices"
	"testing"
	"testing/fstest"
)

func machine(sudoers, extra string) fstest.MapFS {
	return fstest.MapFS{
		"etc/passwd": {Data: []byte("root:x:0:0:root:/root:/bin/bash\n# note\nbroken\ndaemon:x:1:1::/usr/sbin:/usr/sbin/nologin\n" +
			"ayse:x:1000:1000:Ayşe,,,:/home/ayse:/bin/zsh\nold:x:1001:1001::/home/old:\n")},
		"etc/group":             {Data: []byte("root:x:0:\nsudo:x:27:ayse,old\nayse:x:1000:\ndocker:x:999:old\n")},
		"etc/sudoers":           {Data: []byte(sudoers)},
		"etc/sudoers.d/90-init": {Data: []byte(extra)},
		"etc/sudoers.d/x.bak":   {Data: []byte("ayse ALL=(ALL) NOPASSWD: ALL\n")},
	}
}

func TestLookup(t *testing.T) {
	t.Parallel()
	root := machine("", "")
	u, ok := Lookup(root, "ayse")
	if want := (User{"ayse", 1000, 1000, "/home/ayse", "/bin/zsh"}); !ok || u != want || !u.CanLogIn() {
		t.Errorf("user = %+v, %v", u, ok)
	}
	if got := u.Groups(root); !slices.Equal(got, []string{"sudo", "ayse"}) {
		t.Errorf("groups = %v", got)
	}
	if old, _ := LookupID(root, 1001); old.Shell != "/bin/sh" || !slices.Contains(old.Groups(root), "docker") {
		t.Errorf("old = %+v", old)
	}
	if daemon, _ := Lookup(root, "daemon"); daemon.CanLogIn() {
		t.Error("nologin counts as a shell")
	}
	if _, ok := Lookup(root, "nobody"); ok {
		t.Error("found a missing user")
	}
	if _, ok := Lookup(fstest.MapFS{}, "ayse"); ok {
		t.Error("found a user without a file")
	}
}

func TestSudoWithoutPassword(t *testing.T) {
	t.Parallel()
	for _, tt := range []struct {
		name, sudoers, extra string
		want                 bool
	}{
		{"with a password", "%sudo ALL=(ALL:ALL) ALL\n", "", false},
		{"user", "", "ayse ALL=(ALL) NOPASSWD:ALL\n", true},
		{"tab", "ayse\tALL=(ALL) NOPASSWD:ALL\n", "", true},
		{"uid", "#1000 ALL=(ALL) NOPASSWD:ALL\n", "", true},
		{"group", "%sudo ALL=(ALL) NOPASSWD: ALL\n", "", true},
		{"list", "old, ayse ALL=(ALL) NOPASSWD: ALL\n", "", true},
		{"alias", "ADMINS ALL=(ALL) NOPASSWD: ALL\n", "", true},
		{"two lines", "ayse ALL=(ALL) \\\n  NOPASSWD: ALL\n", "", true},
		{"another user", "old ALL=(ALL) NOPASSWD: ALL\n", "", false},
		{"another group", "%docker ALL=(ALL) NOPASSWD: ALL\n", "", false},
		{"comment", "# ayse ALL=(ALL) NOPASSWD: ALL\n", "", false},
	} {
		root := machine(tt.sudoers, tt.extra)
		u, _ := Lookup(root, "ayse")
		if got := u.SudoWithoutPassword(root); got != tt.want {
			t.Errorf("%s: %v, want %v", tt.name, got, tt.want)
		}
	}
}
