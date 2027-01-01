// Package account reads the Linux users of the machine from /etc. Users of a directory
// service such as LDAP are not found.
package account

import (
	"bufio"
	"io/fs"
	"path"
	"slices"
	"strconv"
	"strings"
)

// User is an entry of /etc/passwd.
type User struct {
	Name     string
	UID, GID int
	Home     string
	Shell    string
}

// Lookup returns the user with the given name.
func Lookup(root fs.FS, name string) (User, bool) {
	return find(root, func(u User) bool { return u.Name == name })
}

// LookupID returns the user with the given uid.
func LookupID(root fs.FS, uid int) (User, bool) {
	return find(root, func(u User) bool { return u.UID == uid })
}

func find(root fs.FS, wanted func(User) bool) (User, bool) {
	for _, line := range lines(root, "etc/passwd") {
		f := strings.Split(line, ":")
		if len(f) != 7 {
			continue
		}
		uid, uidErr := strconv.Atoi(f[2])
		gid, gidErr := strconv.Atoi(f[3])
		u := User{Name: f[0], UID: uid, GID: gid, Home: f[5], Shell: f[6]}
		if u.Shell == "" {
			u.Shell = "/bin/sh" // passwd(5)
		}
		if uidErr == nil && gidErr == nil && wanted(u) {
			return u, true
		}
	}
	return User{}, false
}

// CanLogIn reports whether the shell of the user is a real one.
func (u User) CanLogIn() bool {
	base := path.Base(u.Shell)
	return path.IsAbs(u.Shell) && base != "nologin" && base != "false"
}

// Groups returns the names of the user's groups.
func (u User) Groups(root fs.FS) []string {
	var groups []string
	for _, line := range lines(root, "etc/group") {
		f := strings.Split(line, ":")
		if len(f) == 4 && (f[2] == strconv.Itoa(u.GID) || slices.Contains(strings.Split(f[3], ","), u.Name)) {
			groups = append(groups, f[0])
		}
	}
	return groups
}

// SudoWithoutPassword reports whether a rule in /etc/sudoers or /etc/sudoers.d seems to
// let the user run something without a password. Aliases count as a match: a needless
// warning is better than a missing one.
func (u User) SudoWithoutPassword(root fs.FS) bool {
	files := []string{"etc/sudoers"}
	entries, _ := fs.ReadDir(root, "etc/sudoers.d")
	for _, e := range entries {
		if !strings.ContainsAny(e.Name(), ".~") { // sudo skips those
			files = append(files, "etc/sudoers.d/"+e.Name())
		}
	}
	groups := u.Groups(root)
	for _, file := range files {
		rule := ""
		for _, line := range lines(root, file) {
			rule += line
			if joined, more := strings.CutSuffix(rule, `\`); more {
				rule = joined
				continue
			}
			if strings.Contains(rule, "NOPASSWD") && u.isNamedBy(rule, groups) {
				return true
			}
			rule = ""
		}
	}
	return false
}

func (u User) isNamedBy(rule string, groups []string) bool {
	who, _, _ := strings.Cut(strings.TrimSpace(strings.ReplaceAll(rule, ", ", ",")), " ")
	who, _, _ = strings.Cut(who, "\t")
	for name := range strings.SplitSeq(who, ",") {
		group, isGroup := strings.CutPrefix(name, "%")
		switch {
		case isGroup && slices.Contains(groups, group), name == u.Name, name == "#"+strconv.Itoa(u.UID):
			return true
		case !isGroup && name != "" && name == strings.ToUpper(name) && name[0] >= 'A' && name[0] <= 'Z': // ALL or an alias
			return true
		}
	}
	return false
}

// lines returns the lines of a file without comments, or nothing if it cannot be read.
func lines(root fs.FS, name string) []string {
	f, err := root.Open(name)
	if err != nil {
		return nil
	}
	defer func() { _ = f.Close() }()
	var out []string
	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		// "#1000" at the start of a sudo rule is a uid.
		comment := strings.HasPrefix(line, "#") && (len(line) == 1 || line[1] < '0' || line[1] > '9')
		if line != "" && !comment {
			out = append(out, line)
		}
	}
	return out
}
