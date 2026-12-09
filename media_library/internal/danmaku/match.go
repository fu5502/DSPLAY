package danmaku

import (
	"context"
	"encoding/json"
	"path"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"unicode"

	"golang.org/x/text/unicode/norm"

	"io.github.fu5502/media_library/internal/library"
)

// Reuse the work already scraped for this library item. Matching does not need
// another network lookup. Episode-level titles, IDs and years are never used here.
func (s *Service) enrichMatchWork(ctx context.Context, req *MatchRequest) {
	if req.Work.TmdbID == "" {
		return
	}
	if req.isEpisode() && req.Work.SeasonYear == 0 && req.Season > 0 {
		var seasonPayload string
		if s.store.ReadDB().QueryRowContext(ctx,
			`SELECT payload_json FROM meta_seasons_cache WHERE provider='tmdb' AND external_id=? AND season_number=?
			 ORDER BY fetched_at DESC LIMIT 1`, req.Work.TmdbID, req.Season).Scan(&seasonPayload) == nil {
			var season struct {
				AirDate string `json:"air_date"`
			}
			if json.Unmarshal([]byte(seasonPayload), &season) == nil && len(season.AirDate) >= 4 {
				if y, err := strconv.Atoi(season.AirDate[:4]); err == nil && y > 0 {
					req.Work.SeasonYear = y
				}
			}
		}
	}
	kind := "movie"
	if req.isEpisode() {
		kind = "show"
	}
	var payload string
	err := s.store.ReadDB().QueryRowContext(ctx,
		`SELECT payload_json FROM meta_works_cache WHERE provider='tmdb' AND kind=? AND external_id=?
		 ORDER BY fetched_at DESC LIMIT 1`, kind, req.Work.TmdbID).Scan(&payload)
	var cached WorkIdentity
	if err != nil || json.Unmarshal([]byte(payload), &cached) != nil {
		return
	}
	req.Work.Aliases = append(slices.Clone(req.Work.Aliases), cached.Title, cached.OriginalTitle)
	req.Work.Aliases = append(req.Work.Aliases, cached.Aliases...)
	if req.Work.Year == 0 {
		req.Work.Year = cached.Year
	}
	if len(req.Work.Genres) == 0 {
		req.Work.Genres = cached.Genres
	}
}

func (r MatchRequest) isEpisode() bool {
	return strings.EqualFold(strings.TrimSpace(r.Kind), "episode") || r.Episode > 0 || r.Special
}

var (
	yearSuffix     = regexp.MustCompile(`\s*[(\[]((?:19|20)\d{2})[)\]]\s*$`)
	seasonSuffix   = regexp.MustCompile(`(?i)(第\s*[0-9零〇一二三四五六七八九十百两兩]+\s*季|(?:\bseason\s*|\bs)\d{1,2})\s*$`)
	providerSuffix = regexp.MustCompile(`(?i)(?:】\s*|\s+)from\s+([\w.-]+)\s*$`)
	categorySuffix = regexp.MustCompile(`【([^【】]+)】\s*$`)
	episodePrefix    = regexp.MustCompile(`^【[^【】]+】\s*`)
	extraLabel       = regexp.MustCompile(`(?i)(?:^|[\s【(：:集话話期])(?:预告片?|預告片?|花絮|片花|trailer|teaser|preview)(?:$|[\s】)播：:]|第)`)
	varietySplitPart = regexp.MustCompile(`第\s*[0-9零〇一二三四五六七八九十百两兩]+\s*期\s*([上下])(?:$|[\s：:】(（!！,，|｜])`)
	varietyExtraPart = regexp.MustCompile(`(?i)加更|先导|纯享|彩蛋|会员|plus|超前`)
)

func titleKey(s string) string {
	return strings.Map(func(r rune) rune {
		if unicode.IsSpace(r) || strings.ContainsRune("·・._-—–:：'’", r) {
			return -1
		}
		return unicode.ToLower(r)
	}, norm.NFKC.String(strings.TrimSpace(s)))
}

func stripSeason(s string) (string, *int) {
	if pos := seasonSuffix.FindStringIndex(s); pos != nil {
		return strings.TrimSpace(s[:pos[0]]), library.ParseFolderName(s[pos[0]:]).Season
	}
	return s, nil
}

type matchTarget struct {
	titles                            map[string]bool
	series, special, animated         bool
	year, seasonYear, season, episode int
	episodeTitle                      string
}

func newMatchTarget(req MatchRequest) matchTarget {
	w := matchTarget{titles: make(map[string]bool), series: req.isEpisode(), special: req.Special,
		year: req.Work.Year, seasonYear: req.Work.SeasonYear, season: req.Season, episode: req.Episode, episodeTitle: titleKey(req.EpisodeTitle)}
	file := library.ParseFileName(path.Base(strings.ReplaceAll(req.FileName, "\\", "/")))
	if req.Kind == "" && (file.HasEpisodeMarker() || file.LooseEpisode != nil) {
		w.series = true
	}
	if w.series {
		if w.season == 0 && file.IsSpecial && file.Episode != nil {
			w.special = true
		}
		if w.season == 0 && file.Season != nil && !w.special {
			w.season = *file.Season
			w.special = w.season == 0
		}
		if w.episode == 0 {
			if file.Episode != nil {
				w.episode = *file.Episode
			} else if file.LooseEpisode != nil {
				w.episode = *file.LooseEpisode
			}
		}
	}
	names := append([]string{req.Work.Title, req.Work.OriginalTitle}, req.Work.Aliases...)
	if w.series {
		names = append(names, req.ShowTitle)
		// Before structured work metadata, title-only callers used title as the series name.
		if req.ShowTitle == "" && req.Work.Title == "" && req.FileName == "" {
			names = append(names, req.Title)
		}
	} else {
		names = append(names, req.Title, req.OriginalTitle)
		if w.year == 0 {
			w.year = req.Year
		}
	}
	addTitle := func(name string) {
		if w.series {
			base, season := stripSeason(name)
			if season != nil && (w.season == *season || (w.season == 0 && !w.special)) {
				name = base
				if w.season == 0 {
					w.season = *season
				}
			}
		}
		if key := titleKey(name); key != "" {
			w.titles[key] = true
		}
	}
	for _, name := range names {
		addTitle(name)
	}
	if len(w.titles) == 0 && req.FileName != "" {
		addTitle(file.Title)
		if !w.series && w.year == 0 && file.Year != nil {
			w.year = *file.Year
		}
	}
	for _, genre := range req.Work.Genres {
		switch titleKey(genre) {
		case "动画", "動畫", "动漫", "動漫", "animation", "anime":
			w.animated = true
		}
	}
	return w
}

type candidateWork struct {
	name, category string
	season         *int
	year           int
}

func parseCandidate(item MatchItem, series bool) candidateWork {
	s := strings.TrimSpace(norm.NFKC.String(item.AnimeTitle))
	if m := providerSuffix.FindStringSubmatchIndex(s); m != nil {
		// Keep the closing bracket for category parsing. A bare "from" can
		// also be part of a real title (e.g. The Man from Earth).
		if strings.HasPrefix(s[m[0]:], "】") {
			s = s[:m[0]+len("】")]
		} else if slices.Contains([]string{"360", "qq", "tencent", "iqiyi", "qiyi", "youku", "imgo", "mgtv", "bilibili", "migu", "sohu", "dandan", "dandanplay", "leshi", "xigua", "bahamut"}, strings.ToLower(s[m[2]:m[3]])) {
			s = s[:m[0]]
		}
	}
	category := firstNonEmpty(item.TypeDescription, item.Type)
	if m := categorySuffix.FindStringSubmatchIndex(s); m != nil {
		label := s[m[2]:m[3]]
		if label == item.TypeDescription || label == item.Type || categoryClass(label) != "" {
			category = label
			s = strings.TrimSpace(s[:m[0]])
		}
	}
	c := candidateWork{category: categoryClass(category)}
	if series {
		s, c.season = stripSeason(s)
	}
	if m := yearSuffix.FindStringSubmatchIndex(s); m != nil {
		c.year, _ = strconv.Atoi(s[m[2]:m[3]])
		s = strings.TrimSpace(s[:m[0]])
	}
	if series && c.season == nil {
		s, c.season = stripSeason(s)
	}
	c.name = titleKey(s)
	return c
}

func categoryClass(label string) string {
	switch strings.ToLower(label) {
	case "动画", "動畫", "动漫", "動漫", "animation", "anime", "tv动画", "tv動畫":
		return "animation"
	case "电影", "電影", "movie", "theatrical":
		return "movie"
	case "电视剧", "電視劇", "剧集", "劇集", "tv", "tvseries", "tv series", "国产剧", "國產劇", "美剧", "韩剧", "日剧", "港剧", "台剧", "欧美剧":
		return "series"
	case "综艺", "綜藝":
		return "variety"
	}
	return ""
}

func (w matchTarget) matchesEpisode(label string, season *int, variety bool) bool {
	label = episodePrefix.ReplaceAllString(strings.TrimSpace(norm.NFKC.String(label)), "")
	// Append an extension so a dotted episode marker is not parsed as one.
	ep := library.ParseFileName(label + ".mkv")
	if season != nil && ep.Season != nil && *season != *ep.Season {
		return false
	}
	if ep.Season != nil {
		season = ep.Season
	}
	if w.special != (ep.IsSpecial || (season != nil && *season == 0)) {
		return false
	}
	if season != nil && *season != w.season && !(w.season == 0 && *season == 1 && !w.special) {
		return false
	}
	if w.season > 1 && season == nil {
		return false
	}
	number := ep.Episode
	if number == nil {
		number = ep.LooseEpisode
	}
	if number != nil && w.episode > 0 {
		if ep.EpisodeEnd != nil {
			return false
		}
		if *number == w.episode {
			return true
		}
		// Platforms split one variety issue into 上/下 parts while TMDB and
		// file names number the parts sequentially (第8期下 = E16).
		if variety && !varietyExtraPart.MatchString(label) {
			if m := varietySplitPart.FindStringSubmatch(label); m != nil {
				mapped := *number * 2
				if m[1] == "上" {
					mapped--
				}
				return mapped == w.episode
			}
		}
		return false
	}
	return w.episodeTitle != "" && titleKey(label) == w.episodeTitle
}

func (w matchTarget) playable(item MatchItem, c candidateWork) bool {
	if !w.titles[c.name] || (item.EpisodeID == "" && item.SourceURL == "") {
		return false
	}
	if !w.special && extraLabel.MatchString(norm.NFKC.String(item.EpisodeTitle)) {
		return false
	}
	if w.series {
		return c.category != "movie" && w.matchesEpisode(item.EpisodeTitle, c.season, c.category == "variety")
	}
	switch c.category {
	case "series", "variety":
		return false
	case "movie":
		return true
	}
	ep := library.ParseFileName(episodePrefix.ReplaceAllString(item.EpisodeTitle, "") + ".mkv")
	return ep.Episode == nil && ep.Season == nil
}

// A conflicting year or media type is evidence of a different edition. Platform
// preference is only used after this function has resolved the work and episode.
func (w matchTarget) selectMatches(raw MatchResult) (MatchResult, bool) {
	result := MatchResult{Matches: []MatchItem{}, QueryUsed: raw.QueryUsed, Cached: raw.Cached}
	if !raw.Matched {
		return result, false
	}
	var best []MatchItem
	bestRank := -1
	years := map[int]bool{}
	classes := map[string]bool{}
	conflictingYear := false
	for _, item := range raw.Matches {
		c := parseCandidate(item, w.series)
		if !w.playable(item, c) {
			continue
		}
		yearMatch := c.year > 0 && (c.year == w.year || (w.series && c.year == w.seasonYear))
		// Without a season year, a later season tagged with the same season number
		// carries its own air year, not the show's first-air year.
		laterSeason := w.series && w.seasonYear == 0 && w.season > 1 && c.season != nil && *c.season == w.season && c.year >= w.year
		if (w.year > 0 || w.seasonYear > 0) && c.year > 0 && !yearMatch && !laterSeason {
			conflictingYear = true
			continue
		}
		rank := 0
		if yearMatch {
			rank += 2
		}
		if w.animated && c.category == "animation" {
			rank++
		}
		if rank < bestRank {
			continue
		}
		if rank > bestRank {
			bestRank = rank
			best = nil
			clear(years)
			clear(classes)
		}
		best = append(best, item)
		years[c.year] = true
		if c.category != "" {
			classes[c.category] = true
		}
	}
	if len(years) > 1 || len(classes) > 1 || (conflictingYear && years[0]) {
		return result, true
	}
	// Two different episodes on the same platform with equally strong evidence
	// (e.g. two cuts of the same episode) need a manual selection.
	platformEpisodes := make(map[string]string)
	for _, item := range best {
		if years[0] && len(best) > 1 && (item.AnimeID == "" || item.AnimeID != best[0].AnimeID) {
			return result, true
		}
		platform := detectMatchPlatform(item)
		id := firstNonEmpty(item.EpisodeID, item.SourceURL)
		if previous := platformEpisodes[platform]; previous != "" && previous != id {
			return result, true
		}
		platformEpisodes[platform] = id
	}
	if len(best) > 0 {
		result.Matches, result.Matched = best, true
	}
	return result, false
}
