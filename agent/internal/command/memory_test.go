package command

import (
	"strconv"
	"testing"
)

func TestMemoryKeepsTheLastThousand(t *testing.T) {
	var m memory
	const total = 2*memorySize + 500
	for i := range total {
		if !m.add(strconv.Itoa(i)) {
			t.Fatalf("%d is new", i)
		}
	}
	if len(m.known) != memorySize || len(m.ids) != memorySize {
		t.Errorf("%d and %d entries, want %d", len(m.known), len(m.ids), memorySize)
	}
	for i := total - memorySize; i < total; i++ {
		if m.add(strconv.Itoa(i)) {
			t.Fatalf("%d was forgotten", i)
		}
	}
	if !m.add(strconv.Itoa(total - memorySize - 1)) {
		t.Error("an older ID is still known")
	}
}
