package buffer_test

import (
	"slices"
	"testing"

	"github.com/Mustafayildiiz/ServerHelm/agent/internal/buffer"
)

func want(t *testing.T, b *buffer.Buffer[int], items ...int) {
	t.Helper()
	if got := b.Oldest(100); !slices.Equal(got, items) || b.Len() != len(items) {
		t.Errorf("buffer = %v (length %d), want %v", got, b.Len(), items)
	}
}

func TestBufferKeepsTheNewestInOrder(t *testing.T) {
	b := buffer.New[int](3)
	want(t, b)
	for i := 1; i <= 3; i++ {
		b.Push(i)
	}
	want(t, b, 1, 2, 3)
	b.Push(4)
	b.Push(5)
	want(t, b, 3, 4, 5)
}

func TestOldestAndRemove(t *testing.T) {
	b := buffer.New[int](3)
	for i := 1; i <= 3; i++ {
		b.Push(i)
	}
	batch := b.Oldest(2)
	if !slices.Equal(batch, []int{1, 2}) {
		t.Errorf("Oldest(2) = %v", batch)
	}
	want(t, b, 1, 2, 3) // still there until the batch was delivered

	b.Push(4)
	b.Push(5)
	if !slices.Equal(batch, []int{1, 2}) {
		t.Errorf("the batch changed to %v", batch)
	}
	b.Remove(2)
	want(t, b, 5)
	b.Remove(2)
	want(t, b)
	b.Push(6)
	want(t, b, 6)
}
