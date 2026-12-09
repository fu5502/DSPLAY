package account

import "io.github.fu5502/media_library/internal/db"

type Principal struct {
 AccountID string `json:"account_id"`
	TokenID          string `json:"token_id"`
	Nickname         string `json:"nickname"`
	DeviceID         string `json:"device_id"`
	DeviceClass      string `json:"device_class"`
	ExpiresAt        int64  `json:"expires_at"`
}

// IsValidDeviceClass checks whether deviceClass matches a recognized client device class.
func IsValidDeviceClass(deviceClass string) bool {
	switch deviceClass {
	case db.DeviceClassDesktop, db.DeviceClassPhone, db.DeviceClassTablet, db.DeviceClassTV, db.DeviceClassWeb:
		return true
	default:
		return false
	}
}
