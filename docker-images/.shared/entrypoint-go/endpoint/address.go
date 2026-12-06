package endpoint

import "strings"

// TCPAddress extracts a host and port without including URL credentials
func TCPAddress(rawURL, secureScheme, defaultPort, securePort string) string {
	address := rawURL
	if _, after, found := strings.Cut(address, "://"); found {
		address = after
	}
	address, _, _ = strings.Cut(address, "/")
	address, _, _ = strings.Cut(address, "?")
	address, _, _ = strings.Cut(address, "#")
	if index := strings.LastIndex(address, "@"); index >= 0 {
		address = address[index+1:]
	}
	if strings.HasSuffix(address, "]") || !strings.Contains(address, ":") {
		port := defaultPort
		if strings.HasPrefix(rawURL, secureScheme+"://") {
			port = securePort
		}
		address += ":" + port
	}
	return address
}
