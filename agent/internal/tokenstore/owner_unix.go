//go:build unix

package tokenstore

import (
	"errors"
	"os"
	"syscall"
)

func dirOwner(dir string) (uid, gid int, err error) {
	info, err := os.Stat(dir)
	if err != nil {
		return 0, 0, err
	}
	stat, ok := info.Sys().(*syscall.Stat_t)
	if !ok {
		return 0, 0, errors.New("file owner is not available")
	}
	return int(stat.Uid), int(stat.Gid), nil
}
