package httpcheck

import (
	"fmt"
	"io"
	"net/http"
)

// Check executes a request and reports HTTP errors or failures reading the response
func Check(client *http.Client, request *http.Request) error {
	response, err := client.Do(request)
	if err != nil {
		return err
	}
	defer response.Body.Close()
	if response.StatusCode >= 400 {
		return fmt.Errorf("HTTP request returned status %d", response.StatusCode)
	}
	_, err = io.Copy(io.Discard, response.Body)
	return err
}
