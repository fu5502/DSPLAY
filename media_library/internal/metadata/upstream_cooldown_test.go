package metadata

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"
)

type unresponsiveUpstream struct{}

func (unresponsiveUpstream) RoundTrip(r *http.Request) (*http.Response, error) {
	<-r.Context().Done()
	return nil, r.Context().Err()
}

func TestMetadataRequestTimeouts(t *testing.T) {
	for _, tc := range []struct {
		source string
		limit  time.Duration
	}{{"TMDB", 6 * time.Second}, {"Bangumi", 4 * time.Second}, {"DoubanWeb", 4 * time.Second}} {
		t.Run(tc.source, func(t *testing.T) {
			svc, _ := openTestMetadataService(t)
			client, err := svc.HTTPClientForProxy("")
			if err != nil {
				t.Fatal(err)
			}
			client.Transport = unresponsiveUpstream{}
			synctest.Test(t, func(t *testing.T) {
				start := time.Now()
				_, _, err := svc.doUpstreamBytes(t.Context(), http.MethodGet, "http://example.test/search", "", nil, nil, tc.source)
				if elapsed := time.Since(start); elapsed != tc.limit || !errors.Is(err, ErrUpstream) {
					t.Fatalf("elapsed=%v, expected %v, err=%v", elapsed, tc.limit, err)
				}
				_, _, err = svc.doUpstreamBytes(t.Context(), http.MethodGet, "http://example.test/work", "", nil, nil, tc.source)
				if !errors.Is(err, errUpstreamCooling) {
					t.Fatalf("expected immediate cooldown after first timeout, got %v", err)
				}
			})
		})
	}
}

func TestUpstreamBackoffAndSingleRecoveryProbe(t *testing.T) {
	var cooldowns upstreamCooldowns
	key := metadataUpstream("Bangumi", "example.test")
	now := time.Unix(1_800_000_000, 0)
	acquire := func() *upstreamState {
		t.Helper()
		state, err := cooldowns.acquire(key, now)
		if err != nil {
			t.Fatal(err)
		}
		return state
	}
	blocked := func(wantRetry time.Time) {
		t.Helper()
		_, err := cooldowns.acquire(key, now)
		if !errors.Is(err, errUpstreamCooling) {
			t.Fatalf("expected cooldown, got %v", err)
		}
		if retry, ok := UpstreamRetryAt(err); !ok || !retry.Equal(wantRetry) {
			t.Fatalf("expected retry at %v, got %v", wantRetry, retry)
		}
	}
	old := acquire()
	cooldowns.record(key, acquire(), now, 503, "", nil)
	cooldowns.record(key, acquire(), now, 404, "", nil) // a real answer resets failures
	cooldowns.record(key, acquire(), now, 503, "", nil)
	cooldowns.record(key, acquire(), now, 0, "", context.Canceled)
	cooldowns.record(key, acquire(), now, 503, "", nil)
	cooldowns.record(key, old, now, 200, "", nil) // late success from before cooldown
	for _, minutes := range []int{1, 2, 4, 8, 15, 15} {
		now = now.Add(time.Duration(minutes)*time.Minute - time.Millisecond)
		blocked(now.Add(time.Millisecond))
		now = now.Add(time.Millisecond)
		probe := acquire()
		blocked(now.Add(time.Second))
		cooldowns.record(key, probe, now, 0, "", context.DeadlineExceeded)
	}
	now = now.Add(15 * time.Minute)
	cooldowns.record(key, acquire(), now, 200, "", nil)
	acquire()
	cooldowns.record(key, acquire(), now, 429, "", nil)
	now = now.Add(time.Minute)
	acquire() // recovery reset the backoff to one minute
}

func TestRateLimitRetryAfterAndIsolation(t *testing.T) {
	var cooldowns upstreamCooldowns
	key := metadataUpstream("TheTvDbLogin", "example.test")
	now := time.Unix(1_800_000_000, 0).UTC()
	first, _ := cooldowns.acquire(key, now)
	second, _ := cooldowns.acquire(key, now)
	cooldowns.record(key, first, now, 429, "10", nil)
	deadline := now.Add(time.Hour)
	cooldowns.record(key, second, now, 429, deadline.Format(http.TimeFormat), nil)
	if _, err := cooldowns.acquire(metadataUpstream("TheTvDb", "example.test"), deadline.Add(-time.Second)); !errors.Is(err, errUpstreamCooling) {
		t.Fatalf("late Retry-After must extend the shared TVDB quota: %v", err)
	}
	for _, other := range []upstreamKey{metadataUpstream("IMDb", "example.test"), metadataUpstream("TheTvDb", "new.test")} {
		if _, err := cooldowns.acquire(other, now); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := cooldowns.acquire(key, deadline); err != nil {
		t.Fatal(err)
	}
}

func TestTimedOutUpstreamIsSkippedAcrossRequests(t *testing.T) {
	for _, stage := range []string{"headers", "body", "408", "504"} {
		t.Run(stage, func(t *testing.T) {
			svc, _ := openTestMetadataService(t)
			var hits atomic.Int32
			upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				hits.Add(1)
				switch stage {
				case "408":
					w.WriteHeader(http.StatusRequestTimeout)
					return
				case "504":
					w.WriteHeader(http.StatusGatewayTimeout)
					return
				case "body":
					w.Header().Set("Content-Length", "20")
					w.(http.Flusher).Flush()
				}
				<-r.Context().Done()
			}))
			defer upstream.Close()
			ctx, cancel := context.WithTimeout(context.Background(), 250*time.Millisecond)
			_, _, err := svc.doUpstreamBytes(ctx, http.MethodGet, upstream.URL+"/search", "", nil, nil, "Bangumi")
			cancel()
			if !errors.Is(err, ErrUpstream) {
				t.Fatalf("expected upstream error, got %v", err)
			}
			ctx, cancel = context.WithTimeout(context.Background(), time.Second)
			defer cancel()
			_, _, err = svc.doUpstreamBytes(ctx, http.MethodGet, upstream.URL+"/details", "", nil, nil, "Bangumi")
			if !errors.Is(err, errUpstreamCooling) || hits.Load() != 1 {
				t.Fatalf("first timeout should cool the source: hits=%d err=%v", hits.Load(), err)
			}
		})
	}
}
