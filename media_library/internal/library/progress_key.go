package library

import "fmt"

func BuildWorkProgressKey(workKey string, seasonNum, episodeNum int) string {
	if seasonNum >= 0 || episodeNum >= 0 {
		if seasonNum < 0 {
			seasonNum = 0
		}
		if episodeNum < 0 {
			episodeNum = 0
		}
		return fmt.Sprintf("%s:s%d:e%d", workKey, seasonNum, episodeNum)
	}
	return workKey
}
