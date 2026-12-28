package main

import (
	"testing"
	"testing/fstest"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestChoose(t *testing.T) {
	names, err := readNames([]byte("file,used by\nslots/bomb,Empty slot\nships/scout-1,\"Scout, picture 1\"\nships/scout-2,Scout\n"))
	require.NoError(t, err)
	found, unused, err := choose(fstest.MapFS{
		"ships/scout-1.png":  {},
		"ships/scout-1.svg":  {},
		"ships/scout-1.webp": {},
		"ships/scout-2.gif":  {},
		"ships/skout-2.png":  {},
		"slots/bomb.webp":    {},
		".DS_Store":          {},
	}, names)
	require.NoError(t, err)
	assert.Equal(t, map[string]string{"ships/scout-1": "ships/scout-1.svg", "slots/bomb": "slots/bomb.webp"}, found)
	assert.ElementsMatch(t, []string{"ships/scout-1.png", "ships/scout-1.webp", "ships/scout-2.gif", "ships/skout-2.png"}, unused)

	module := string(elm(names, found))
	assert.Contains(t, module, "[ ( \"ships/scout-1\", \"ships/scout-1.svg\" )\n        , ( \"slots/bomb\", \"slots/bomb.webp\" )\n        ]")
	assert.Contains(t, module, "[ \"ships/scout-1\"\n    , \"ships/scout-2\"\n    , \"slots/bomb\"\n    ]")
	assert.Contains(t, string(elm(names, nil)), "Dict.fromList\n        [ \n        ]", "still a module without any picture")
}
