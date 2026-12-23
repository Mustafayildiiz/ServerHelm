//go:build !unix

package tokenstore

import "errors"

// dirOwner is never reached in practice: os.Geteuid returns -1 here.
func dirOwner(string) (uid, gid int, err error) {
	return 0, 0, errors.New("file owners are not supported on this system")
}
