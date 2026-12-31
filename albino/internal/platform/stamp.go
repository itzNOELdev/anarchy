package platform

import (
	"crypto/sha256"
	"encoding/hex"
	"io"
	"io/fs"
	"os"
)

// Undated reports whether a file has no date of its own. Every file of the
// system's image is dated 1970, so an update changes one without its date
// saying so.
func Undated(info fs.FileInfo) bool {
	return info.ModTime().Unix() <= 1
}

// ContentStamp is what an undated file is known by in a cache: a short hash of
// its contents. It is empty for a file whose date can be trusted.
func ContentStamp(path string, info fs.FileInfo) string {
	if !Undated(info) {
		return ""
	}
	file, err := os.Open(path)
	if err != nil {
		return ""
	}
	defer file.Close()
	sum := sha256.New()
	if _, err := io.Copy(sum, file); err != nil {
		return ""
	}
	return hex.EncodeToString(sum.Sum(nil)[:8])
}
