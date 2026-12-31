package main

import (
	"hash/fnv"
	"os"
	"reflect"
	"regexp"
	"strconv"
	"testing"
)

// The window calls App's methods by a number made from their names, and the
// package is built with the bindings as committed. A method renamed without
// `make bindings` would only fail once somebody uses it.
func TestCommittedBindingsCallExistingMethods(t *testing.T) {
	data, err := os.ReadFile("frontend/bindings/albino/app.ts")
	if err != nil {
		t.Fatal(err)
	}
	calls := regexp.MustCompile(`(?s)export function (\w+)\(.*?\$Call\.ByID\((\d+)`).FindAllStringSubmatch(string(data), -1)
	if len(calls) == 0 {
		t.Fatal("no calls in the bindings")
	}
	app := reflect.TypeOf(&App{})
	for _, call := range calls {
		if _, ok := app.MethodByName(call[1]); !ok {
			t.Errorf("App has no method %s", call[1])
		}
		h := fnv.New32a()
		h.Write([]byte("main.App." + call[1]))
		if want := strconv.FormatUint(uint64(h.Sum32()), 10); call[2] != want {
			t.Errorf("%s is called as %s; want %s", call[1], call[2], want)
		}
	}
}
