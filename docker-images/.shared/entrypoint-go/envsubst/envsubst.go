package envsubst

import (
	"fmt"
	"os"

	"github.com/a8m/envsubst/parse"
)

// RenderFile expands environment variables with the repository's strict envsubst options
func RenderFile(source, destination string) error {
	if err := renderFile(source, destination); err != nil {
		return fmt.Errorf("An error happened during processing of %s to %s: %w", source, destination, err)
	}
	return nil
}

func renderFile(source, destination string) error {
	input, err := os.ReadFile(source)
	if err != nil {
		return fmt.Errorf("read template %s: %w", source, err)
	}
	parser := parse.Parser{
		Name:     "string",
		Env:      os.Environ(),
		Restrict: &parse.Restrictions{NoUnset: true, NoEmpty: true, NoDigit: true},
		Mode:     parse.AllErrors,
	}
	result, err := parser.Parse(string(input))
	if err != nil {
		return fmt.Errorf("expand template %s: %w", source, err)
	}
	if err := os.WriteFile(destination, []byte(result), 0o666); err != nil {
		return fmt.Errorf("write rendered template %s: %w", destination, err)
	}
	return nil
}
