// Command pictures copies the pictures of artwork/new to dist/pictures, and writes the Elm module that tells which ones
// there are: the interface shows a text instead of those that are missing. It only writes what changed.
//
// usage: go run ./tools/pictures, in the folder of the client
package main

import (
	"bytes"
	"encoding/csv"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path"
	"path/filepath"
	"slices"
	"strings"
)

const (
	list   = "artwork/list.csv"
	source = "artwork/new"
	target = "dist/pictures"
	module = "web/generated/Artwork.elm"
)

// kinds are the extensions, the preferred ones first.
var kinds = []string{".svg", ".webp", ".png"}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "pictures:", err)
		os.Exit(1)
	}
}

func run() error {
	content, err := os.ReadFile(list)
	if err != nil {
		return err
	}
	names, err := readNames(content)
	if err != nil {
		return err
	}
	found, unused, err := choose(os.DirFS(source), names)
	if err != nil {
		return err
	}
	for _, file := range unused {
		fmt.Printf("not used by the game: %s\n", path.Join(source, file))
	}
	size, err := copyAll(found)
	if err != nil {
		return err
	}
	if err := write(module, elm(names, found)); err != nil {
		return err
	}
	fmt.Printf("%d of %d pictures, %d kB\n", len(found), len(names), size/1000)
	return nil
}

// readNames gives the first column, without its title.
func readNames(content []byte) ([]string, error) {
	rows, err := csv.NewReader(bytes.NewReader(content)).ReadAll()
	if err != nil {
		return nil, err
	}
	if len(rows) == 0 {
		return nil, errors.New("the list of the pictures is empty")
	}
	var names []string
	for _, row := range rows[1:] {
		names = append(names, row[0])
	}
	slices.Sort(names)
	return names, nil
}

// choose gives the file of each name that has one, and the files that no name uses.
func choose(files fs.FS, names []string) (found map[string]string, unused []string, err error) {
	found = map[string]string{}
	err = fs.WalkDir(files, ".", func(file string, entry fs.DirEntry, err error) error {
		if err != nil || entry.IsDir() || strings.HasPrefix(entry.Name(), ".") {
			return err
		}
		kind := path.Ext(file)
		name := strings.TrimSuffix(file, kind)
		if _, known := slices.BinarySearch(names, name); !known || !slices.Contains(kinds, kind) {
			unused = append(unused, file)
			return nil
		}
		if other, ok := found[name]; ok && slices.Index(kinds, path.Ext(other)) < slices.Index(kinds, kind) {
			unused = append(unused, file)
			return nil
		} else if ok {
			unused = append(unused, other)
		}
		found[name] = file
		return nil
	})
	return found, unused, err
}

// copyAll also deletes what is not in artwork/new anymore.
func copyAll(found map[string]string) (size int, err error) {
	if err := os.MkdirAll(target, 0o755); err != nil { //nolint:gosec // public, like the rest of the client
		return 0, err
	}
	wanted := map[string]bool{}
	for _, file := range found {
		wanted[file] = true
		content, err := os.ReadFile(filepath.Join(source, filepath.FromSlash(file)))
		if err != nil {
			return 0, err
		}
		size += len(content)
		if err := write(filepath.Join(target, filepath.FromSlash(file)), content); err != nil {
			return 0, err
		}
	}
	root, err := os.OpenRoot(target)
	if err != nil {
		return 0, err
	}
	defer func() { _ = root.Close() }()
	return size, fs.WalkDir(root.FS(), ".", func(file string, entry fs.DirEntry, err error) error {
		if err != nil || entry.IsDir() || wanted[file] {
			return err
		}
		return root.Remove(filepath.FromSlash(file))
	})
}

// write leaves a file that is already right as it is: something may be reading it.
func write(file string, content []byte) error {
	if present, err := os.ReadFile(file); err == nil && bytes.Equal(present, content) { //nolint:gosec // our own folders
		return nil
	}
	if err := os.MkdirAll(filepath.Dir(file), 0o755); err != nil { //nolint:gosec // public, like the rest of the client
		return err
	}
	return os.WriteFile(file, content, 0o644) //nolint:gosec // public, like the rest of the client
}

func elm(names []string, found map[string]string) []byte {
	var files, all []string
	for _, name := range names {
		all = append(all, fmt.Sprintf("%q", name))
		if file, ok := found[name]; ok {
			files = append(files, fmt.Sprintf("( %q, %q )", name, file))
		}
	}
	return fmt.Appendf(nil, `module Artwork exposing (files, names)

{-| Made by tools/pictures from artwork: do not change it.
-}

import Dict exposing (Dict)


{-| The file of each picture that we have, in the folder of the pictures.
-}
files : Dict String String
files =
    Dict.fromList
        [ %s
        ]


{-| All those that the game needs.
-}
names : List String
names =
    [ %s
    ]
`, strings.Join(files, "\n        , "), strings.Join(all, "\n    , "))
}
