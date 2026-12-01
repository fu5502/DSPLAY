package events

import (
	"testing"
	"time"
)

func expectNoEvent(t *testing.T, ch <-chan Event, label string) {
	t.Helper()
	select {
	case ev, ok := <-ch:
		if ok {
			t.Fatalf("%s received unexpected event: %+v", label, ev)
		}
	case <-time.After(30 * time.Millisecond):
	}
}

func expectEvent(t *testing.T, ch <-chan Event, wantType string, label string) Event {
	t.Helper()
	select {
	case ev, ok := <-ch:
		if !ok {
			t.Fatalf("%s channel unexpectedly closed", label)
		}
		if ev.Type != wantType {
			t.Fatalf("%s got event type %q, want %q", label, ev.Type, wantType)
		}
		return ev
	case <-time.After(time.Second):
		t.Fatalf("%s timed out waiting for event %q", label, wantType)
		return Event{}
	}
}

func TestHubAccountIsolation(t *testing.T) {
	h := NewHub()

	chA1, unsubA1 := h.SubscribeAccount("hhA")
	defer unsubA1()
	chA2, unsubA2 := h.SubscribeAccount("hhA")
	defer unsubA2()
	chB1, unsubB1 := h.SubscribeAccount("hhB")
	defer unsubB1()

	// Account events reach the account's connected devices and never another account.
	h.PublishToAccount("hhA", "library.changed", map[string]any{"seq": 10})
	expectEvent(t, chA1, "library.changed", "hhA/mem1")
	expectEvent(t, chA2, "library.changed", "hhA/mem2")
	expectNoEvent(t, chB1, "hhB/mem1")

	// Empty account ID must be safely ignored.
	h.PublishToAccount("", "library.changed", nil)
	expectNoEvent(t, chA1, "hhA/mem1 after empty publish")
	expectNoEvent(t, chA2, "hhA/mem2 after empty publish")
	expectNoEvent(t, chB1, "hhB/mem1 after empty publish")
}
