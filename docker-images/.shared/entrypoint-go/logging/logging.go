package logging

import (
	"fmt"
	"os"
	"strings"
	"sync"
	"time"
)

var mutex sync.Mutex

func Info(message string) {
	write("INFO", message)
}

func Error(message string) {
	write("ERROR", message)
}

func write(level, message string) {
	timestamp := time.Now().UTC().Format("2006-01-02T15:04:05.000Z")
	mutex.Lock()
	defer mutex.Unlock()
	for _, line := range strings.Split(message, "\n") {
		fmt.Fprintf(os.Stderr, "%s [%s]: %s\n", timestamp, level, line)
	}
}
