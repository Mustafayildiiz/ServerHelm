package command

// memorySize is fixed by docs/moduller/komut-kuyrugu.md.
const memorySize = 1000

// memory holds the IDs of the last commands. The zero value is empty.
type memory struct {
	known map[string]struct{}
	ids   []string // ring buffer once it is full
	next  int      // the oldest entry of a full ring
}

// add returns false if the ID is already known.
func (m *memory) add(id string) bool {
	if _, ok := m.known[id]; ok {
		return false
	}
	if m.known == nil {
		m.known = make(map[string]struct{})
	}
	if len(m.ids) < memorySize {
		m.ids = append(m.ids, id)
	} else {
		delete(m.known, m.ids[m.next])
		m.ids[m.next] = id
		m.next = (m.next + 1) % memorySize
	}
	m.known[id] = struct{}{}
	return true
}
