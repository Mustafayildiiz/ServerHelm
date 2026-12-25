// Package buffer keeps what could not be sent yet, up to a fixed number.
package buffer

import "slices"

// Buffer holds the newest items in the order in which they were added. It is
// not safe for concurrent use.
type Buffer[T any] struct {
	items    []T
	capacity int
}

// New returns an empty buffer for up to capacity items.
func New[T any](capacity int) *Buffer[T] {
	return &Buffer[T]{capacity: capacity}
}

// Push adds an item. A full buffer drops its oldest one for it.
func (b *Buffer[T]) Push(item T) {
	if len(b.items) == b.capacity {
		b.Remove(1)
	}
	b.items = append(b.items, item)
}

// Oldest returns up to n items, oldest first. They stay in the buffer until
// Remove is called.
func (b *Buffer[T]) Oldest(n int) []T {
	return slices.Clone(b.items[:min(n, len(b.items))])
}

// Remove drops the n oldest items.
func (b *Buffer[T]) Remove(n int) {
	b.items = slices.Delete(b.items, 0, min(n, len(b.items)))
}

// Len returns the number of items.
func (b *Buffer[T]) Len() int {
	return len(b.items)
}
