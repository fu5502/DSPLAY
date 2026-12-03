package danmaku

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
)

func TestAutoMatchIdentity(t *testing.T) {
	series := MatchRequest{Kind: "episode", ShowTitle: "宝珠", Season: 1, Episode: 3, Title: "启程",
		Year: 2027, Work: WorkIdentity{Year: 2026, OriginalTitle: "The Pearl", Aliases: []string{"寶珠"}}}
	s2 := series
	s2.Season, s2.Work.SeasonYear = 2, 2027
	special := series
	special.Season, special.Special = 0, true
	noYear := series
	noYear.Work.Year = 0
	sixth := series
	sixth.Episode = 6
	movie := MatchRequest{Kind: "movie", Title: "The Man from Earth", Year: 2007}
	item := func(title, label string) MatchItem {
		return MatchItem{AnimeTitle: title, EpisodeTitle: label, EpisodeID: "1"}
	}
	variety := MatchRequest{Kind: "episode", ShowTitle: "现在就出发", Season: 4, Episode: 16}
	varietyOdd := variety
	varietyOdd.Episode = 15
	varietyShowYear := variety
	varietyShowYear.Work.Year = 2023
	const varietyTitle = "现在就出发 第四季(2026)【综艺】from tencent"
	correct := item("宝珠(2026)【国产剧】from qq", "【qq】 第3集")
	wrong := item("小恐龙宝珠一家(2023)【动漫】from 360", "【youku】 第3集")
	remake := item("宝珠(2023)【国产剧】from qq", "【qq】 第3集")
	for _, tc := range []struct {
		name      string
		req       MatchRequest
		items     []MatchItem
		wantTitle string
	}{
		{"reported false positive", series, []MatchItem{wrong}, ""},
		{"reported sixth episode", sixth, []MatchItem{item(wrong.AnimeTitle, "【youku】 第6集")}, ""},
		{"select verified work after unrelated first result", series, []MatchItem{wrong, correct}, correct.AnimeTitle},
		{"wrong episode", series, []MatchItem{item(correct.AnimeTitle, "【qq】 第六集")}, ""},
		{"preview of the right episode", series, []MatchItem{item(correct.AnimeTitle, "【qq】 第3集预告")}, ""},
		{"local episode title is not a show alias", series, []MatchItem{item("启程", "第3集")}, ""},
		{"original title, width and case", series, []MatchItem{item("ＴＨＥ ＰＥＡＲＬ（2026）", "E03")}, "ＴＨＥ ＰＥＡＲＬ（2026）"},
		{"trusted alternate title", series, []MatchItem{item("寶珠", "第 三 集")}, "寶珠"},
		{"ignore episode air year in legacy year", series, []MatchItem{correct}, correct.AnimeTitle},
		{"discard dated remake", series, []MatchItem{remake}, ""},
		{"resolve remake with known year", series, []MatchItem{remake, correct}, correct.AnimeTitle},
		{"unknown year competing remakes", noYear, []MatchItem{remake, correct}, ""},
		{"undated result competing with wrong edition", series, []MatchItem{remake, item("宝珠", "第3集")}, ""},
		{"missing candidate year alone", series, []MatchItem{item("宝珠", "第3集")}, "宝珠"},
		{"unmarked second season", s2, []MatchItem{correct}, ""},
		{"season suffix and season release year", s2, []MatchItem{item("宝珠 第二季(2027)【国产剧】from qq", "第三集")}, "宝珠 第二季(2027)【国产剧】from qq"},
		{"contradictory season markers", s2, []MatchItem{item("宝珠 第二季", "S01E03")}, ""},
		{"explicit wrong season", series, []MatchItem{item("宝珠", "S02E03")}, ""},
		{"unidentified episode", series, []MatchItem{item("宝珠", "正片")}, ""},
		{"episode subtitle matches", MatchRequest{Kind: "episode", ShowTitle: "宝珠", Season: 1, Episode: 3, EpisodeTitle: "启程"}, []MatchItem{item("宝珠", "【qq】 启程")}, "宝珠"},
		{"specials do not use the regular episode", special, []MatchItem{correct}, ""},
		{"explicit special", special, []MatchItem{item("宝珠", "S00E03")}, "宝珠"},
		{"regular episode rejects special", series, []MatchItem{item("宝珠", "SP03")}, ""},
		{"real movie title containing from", movie, []MatchItem{item("The Man from Earth (2007)【电影】from qq", "正片")}, "The Man from Earth (2007)【电影】from qq"},
		{"movie and series with same title", movie, []MatchItem{item("The Man from Earth(2007)【国产剧】from qq", "第1集")}, ""},
		{"filename-only legacy client", MatchRequest{FileName: "宝珠.S01E03.mkv"}, []MatchItem{correct}, correct.AnimeTitle},
		{"number is part of the work title", MatchRequest{Kind: "movie", Title: "流浪地球2"}, []MatchItem{item("流浪地球", "正片")}, ""},
		{"real numbered episode with subtitle", MatchRequest{Kind: "episode", ShowTitle: "两京十五日", Episode: 26, Season: 1}, []MatchItem{item("两京十五日(2026)【国产剧】from iqiyi", "【qiyi】 两京十五日第26集 香炉")}, "两京十五日(2026)【国产剧】from iqiyi"},
		{"variety split second half", variety, []MatchItem{item(varietyTitle, "【qq】 第8期下：豪门虐恋！沈腾“拆散”安宇楚然")}, varietyTitle},
		{"variety split first half", varietyOdd, []MatchItem{item(varietyTitle, "【qq】 第8期上：沈腾整蛊")}, varietyTitle},
		{"variety split wrong half", variety, []MatchItem{item(varietyTitle, "【qq】 第8期上：沈腾整蛊")}, ""},
		{"variety sequential numbering", variety, []MatchItem{item(varietyTitle, "【qq】 第16期")}, varietyTitle},
		{"variety bonus part is not mapped", variety, []MatchItem{item(varietyTitle, "【qq】 第8期下 加更版")}, ""},
		{"drama does not map split parts", sixth, []MatchItem{item(correct.AnimeTitle, "【qq】 第3期下")}, ""},
		{"later season keeps its own year", varietyShowYear, []MatchItem{item(varietyTitle, "【qq】 第8期下：豪门虐恋！沈腾“拆散”安宇楚然")}, varietyTitle},
		{"later season marker must match season", varietyShowYear, []MatchItem{item("现在就出发 第三季(2026)【综艺】from tencent", "【qq】 第8期下")}, ""},
	} {
		t.Run(tc.name, func(t *testing.T) {
			got, _ := newMatchTarget(tc.req).selectMatches(MatchResult{Matched: true, Matches: tc.items})
			if got.Matched != (tc.wantTitle != "") || got.Matches == nil {
				t.Fatalf("got %+v", got)
			}
			if tc.wantTitle == "" && len(got.Matches) != 0 || tc.wantTitle != "" && (len(got.Matches) != 1 || got.Matches[0].AnimeTitle != tc.wantTitle) {
				t.Fatalf("unexpected selection: %+v", got)
			}
		})
	}
}

func TestMatchUsesWorkOnEveryCacheRead(t *testing.T) {
	var queries []string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var q map[string]string
		_ = json.NewDecoder(r.Body).Decode(&q)
		name := q["fileName"]
		queries = append(queries, name)
		title := "无关剧"
		if name == "宝珠 S01E03" {
			title = "The Pearl (2026)"
		}
		_ = json.NewEncoder(w).Encode(map[string]any{"isMatched": name != "拒绝 S01E03",
			"matches": []map[string]any{{"animeTitle": title, "episodeTitle": "第3集", "episodeId": 10}}})
	}))
	defer srv.Close()
	store := openDanmuTestStore(t, srv.URL, "", true)
	svc := NewService(store)
	_, err := store.DB().Exec(`INSERT INTO meta_works_cache(provider,kind,external_id,lang,payload_json,status,fetched_at,expires_at)
	VALUES ('tmdb','show','318349','zh-CN','{"title":"宝珠","aliases":["The Pearl"],"year":2026}','Ended',1,2)`)
	if err != nil {
		t.Fatal(err)
	}
	req := MatchRequest{Kind: "episode", ShowTitle: "宝珠", Season: 1, Episode: 3, FileName: "video.mkv", Work: WorkIdentity{TmdbID: "318349"}}
	ctx := context.Background()
	match := func(req MatchRequest) MatchResult {
		t.Helper()
		got, err := svc.Match(ctx, req, false)
		if err != nil {
			t.Fatal(err)
		}
		return got
	}
	// The old cache did not preserve the upstream flag, even for exact-looking matches.
	svc.saveSearchCache(hashKey("match:"+strings.ToLower(req.FileName)), MatchResult{Matched: true, Matches: []MatchItem{{AnimeTitle: "宝珠", EpisodeTitle: "第3集", EpisodeID: "stale"}}}, 60000)
	if got := match(req); !got.Matched || got.Matches[0].EpisodeID != "10" || got.QueryUsed != "宝珠 S01E03" {
		t.Fatal(got)
	}
	if !slices.Equal(queries, []string{"video.mkv", "宝珠 S01E03"}) {
		t.Fatal(queries)
	}
	if got := match(req); !got.Cached || !got.Matched || len(queries) != 2 {
		t.Fatal(got, queries)
	}
	req.Work = WorkIdentity{Year: 2023, Aliases: []string{"The Pearl"}}
	if got := match(req); !got.Cached || got.Matched || len(got.Matches) > 0 || len(queries) != 2 {
		t.Fatal(got, queries)
	}
	req.FileName = ""
	req.ShowTitle = "拒绝"
	req.Work = WorkIdentity{Aliases: []string{"无关剧"}}
	if got := match(req); got.Matched || len(got.Matches) > 0 {
		t.Fatal("upstream negative overruled", got)
	}
}

func TestEnrichMatchWorkSeasonYear(t *testing.T) {
	store := openDanmuTestStore(t, "http://127.0.0.1:1", "", true)
	svc := NewService(store)
	for _, q := range []string{
		`INSERT INTO meta_works_cache(provider,kind,external_id,lang,payload_json,status,fetched_at,expires_at)
		 VALUES ('tmdb','show','231620','zh-CN','{"title":"现在就出发","aliases":["Natural High"],"year":2023}','Returning Series',1,2)`,
		`INSERT INTO meta_seasons_cache(provider,external_id,season_number,lang,payload_json,fetched_at,expires_at)
		 VALUES ('tmdb','231620',4,'zh-CN','{"number":4,"air_date":"2026-10-10"}',1,2)`,
	} {
		if _, err := store.DB().Exec(q); err != nil {
			t.Fatal(err)
		}
	}
	req := MatchRequest{Kind: "episode", ShowTitle: "现在就出发", Season: 4, Episode: 16, Work: WorkIdentity{TmdbID: "231620"}}
	svc.enrichMatchWork(context.Background(), &req)
	if req.Work.Year != 2023 || req.Work.SeasonYear != 2026 {
		t.Fatalf("work = %+v", req.Work)
	}
	got, _ := newMatchTarget(req).selectMatches(MatchResult{Matched: true, Matches: []MatchItem{{
		AnimeTitle: "现在就出发 第四季(2026)【综艺】from tencent", EpisodeTitle: "【qq】 第8期下：豪门虐恋", EpisodeID: "10583"}}})
	if !got.Matched || len(got.Matches) != 1 {
		t.Fatalf("got %+v", got)
	}
}
