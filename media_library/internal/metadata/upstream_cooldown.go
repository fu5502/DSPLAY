package metadata

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"

	"io.github.fu5502/media_library/internal/applog"
)

const (
	upstreamFailureThreshold = 2
	initialUpstreamCooldown  = time.Minute
	maxUpstreamBackoff       = 15 * time.Minute
)

var errUpstreamCooling = fmt.Errorf("%w: metadata API is cooling down", ErrUpstream)

type upstreamCoolingError struct {
	provider string
	retryAt  time.Time
}

func (e *upstreamCoolingError) Error() string {
	return fmt.Sprintf("%s: %s (retry at %s)", errUpstreamCooling, e.provider, e.retryAt.Format(time.RFC3339))
}

func (e *upstreamCoolingError) Unwrap() error { return errUpstreamCooling }

// UpstreamRetryAt reports when a request skipped due to cooldown can try again.
func UpstreamRetryAt(err error) (time.Time, bool) {
	var cooling *upstreamCoolingError
	if errors.As(err, &cooling) {
		return cooling.retryAt, true
	}
	return time.Time{}, false
}

type upstreamKey struct{ provider, host string }

func metadataUpstream(service, host string) upstreamKey {
	// The TVDB login and API share one quota. Alternative hosts used by a
	// source (for example IMDb's suggestion CDN) can recover independently.
	provider := strings.TrimSuffix(strings.TrimSuffix(strings.TrimSuffix(service, "Login"), "Suggest"), "Web")
	return upstreamKey{provider, strings.ToLower(host)}
}

type upstreamState struct {
	failures int
	backoff  time.Duration
	retryAt  time.Time
	probing  bool
}

type upstreamCooldowns struct {
	mu     sync.Mutex
	states map[upstreamKey]*upstreamState
}

func (c *upstreamCooldowns) acquire(key upstreamKey, now time.Time) (*upstreamState, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.states == nil {
		c.states = make(map[upstreamKey]*upstreamState)
	}
	state := c.states[key]
	if state == nil {
		state = &upstreamState{}
		c.states[key] = state
	}
	if !state.retryAt.IsZero() {
		if state.probing {
			return nil, &upstreamCoolingError{key.provider, now.Add(time.Second)}
		}
		if now.Before(state.retryAt) {
			return nil, &upstreamCoolingError{key.provider, state.retryAt}
		}
		state.probing = true
	}
	return state, nil
}

func upstreamRetryAt(value string, now time.Time) time.Time {
	value = strings.TrimSpace(value)
	if seconds, err := strconv.ParseUint(value, 10, 32); err == nil {
		return now.Add(time.Duration(seconds) * time.Second)
	}
	if deadline, err := http.ParseTime(value); err == nil {
		if deadline.Before(now) {
			return now
		}
		return deadline
	}
	return time.Time{}
}

func upstreamTimedOut(status int, err error) bool {
	var networkErr net.Error
	return status == http.StatusRequestTimeout || status == http.StatusGatewayTimeout ||
		errors.Is(err, context.DeadlineExceeded) || (errors.As(err, &networkErr) && networkErr.Timeout())
}

func (c *upstreamCooldowns) record(key upstreamKey, ticket *upstreamState, now time.Time, status int, retryAfter string, transportErr error) {
	var deadline time.Time
	if status == http.StatusTooManyRequests || status == http.StatusServiceUnavailable {
		deadline = upstreamRetryAt(retryAfter, now)
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	state := c.states[key]
	if state != ticket {
		// A late response from before the circuit opened cannot reset it.
		// A longer explicit Retry-After still applies to all callers.
		if deadline.After(now) && deadline.After(state.retryAt) {
			c.states[key] = &upstreamState{backoff: state.backoff, retryAt: deadline}
		}
		return
	}
	wasProbe := state.probing
	state.probing = false
	explicitCooldown := status == http.StatusTooManyRequests || !deadline.IsZero()
	if !explicitCooldown && errors.Is(transportErr, context.Canceled) {
		return
	}
	if !explicitCooldown && !upstreamTimedOut(status, transportErr) {
		transient := status == http.StatusForbidden || status >= 500 || transportErr != nil
		if !transient {
			if wasProbe {
				applog.Infof("metadata", "%s 上游已恢复", key.provider)
			}
			*state = upstreamState{}
			return
		}
		state.failures++
		if !wasProbe && state.failures < upstreamFailureThreshold {
			return
		}
	}
	backoff := min(max(initialUpstreamCooldown, 2*state.backoff), maxUpstreamBackoff)
	if deadline.IsZero() {
		deadline = now.Add(backoff)
	}
	c.states[key] = &upstreamState{retryAt: deadline, backoff: backoff}
	applog.Warnf("metadata", "%s 上游冷却 %s (HTTP %d)", key.provider, deadline.Sub(now).Round(time.Second), status)
}
