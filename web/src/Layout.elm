module Layout exposing (Arrangement, Border(..), Drag, Geometry, Layout(..), Msg(..), Pane(..), Part(..), Places, Saved, Sizes, attributes, choose, decoder, delete, encode, geometry, has, init, isSmall, layouts, now, open, part, placesOf, resize, save, send, setTiles, tilesOf, update, viewBorder, viewCover)

{-| The window layouts of the original (RefitFrameChildren in mdi.c), and more: the player sends the messages, the summary
and the tiles to the panels at the left, at the right and under the map, changes the sizes by the borders, and saves the
result with a name. The tiles take the height that the messages and the summary leave. Small screens like phones have their
own arrangement, without borders.
-}

import Browser.Dom
import Drag
import Html exposing (Attribute, Html, div, text)
import Html.Attributes exposing (attribute, class, tabindex)
import Html.Events exposing (custom)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Task
import Tiles exposing (Panel(..))


{-| Large2 is not in the original.
-}
type Layout
    = Large
    | Large2
    | Medium
    | Small


layouts : List ( Layout, String )
layouts =
    [ ( Large, "Large Screen" ), ( Large2, "Large Screen 2" ), ( Medium, "Medium Screen" ), ( Small, "Small Screen" ) ]


{-| In pixels: the widths of the panels at the left and at the right (`aside`), and heights, `below` for the panel under the
map.
-}
type alias Sizes =
    { width : Int
    , messages : Int
    , summary : Int
    , aside : Int
    , below : Int
    }


{-| What goes from a panel to another, with the tiles.
-}
type Pane
    = Messages
    | Summary


type alias Places =
    { messages : Panel, summary : Panel }


{-| A layout of the player. `base` gives the place of the toolbar and the height of the tiles.
-}
type alias Saved =
    { name : String
    , base : Layout
    , sizes : Sizes
    , places : Places
    , tiles : Tiles.Arrangements
    }


{-| `chosen` is Nothing until the player chooses: then the window decides. As in the original, Large has its sizes, and
Medium and Small share theirs. `places` is Nothing while the panes are where the layout puts them. `custom` is there while a
saved layout is on the screen, with what the player changed since: the others stay as they were.
-}
type alias Arrangement =
    { chosen : Maybe Layout
    , places : Maybe Places
    , custom : Maybe Saved
    , saved : List Saved
    , toolbar : Bool
    , large : Sizes
    , large2 : Sizes
    , medium : Sizes
    }


{-| The settings that have the tiles too.
-}
type alias With a =
    { a | tiles : Tiles.Arrangements, layout : Arrangement }


init : Arrangement
init =
    { chosen = Nothing
    , places = Nothing
    , custom = Nothing
    , saved = []
    , toolbar = True
    , large = { width = 446, messages = 170, summary = 300, aside = 380, below = 240 }
    , large2 = { width = 446, messages = 170, summary = 300, aside = 380, below = 240 }
    , medium = { width = 446, messages = 150, summary = 240, aside = 380, below = 240 }
    }


{-| In a window of this size. Three panes one under the other need a high one.
-}
now : { a | width : Float, height : Float } -> Arrangement -> Layout
now window { chosen, custom } =
    case ( custom, chosen ) of
        ( Just { base }, _ ) ->
            base

        ( Nothing, Just layout ) ->
            layout

        ( Nothing, Nothing ) ->
            if window.width >= 1600 && window.height >= 900 then
                Large

            else
                Medium


{-| Everything goes back to where this layout has it. The tiles keep their order.
-}
choose : Layout -> With a -> With a
choose layout ({ tiles } as settings) =
    let
        arrangement =
            settings.layout
    in
    { settings
        | layout = { arrangement | chosen = Just layout, places = Nothing, custom = Nothing }
        , tiles = { planet = Tiles.sendAllHome tiles.planet, fleet = Tiles.sendAllHome tiles.fleet }
    }


{-| A saved layout, as it was saved.
-}
open : Saved -> Arrangement -> Arrangement
open saved arrangement =
    { arrangement | custom = Just saved }


{-| What is on the screen, in the place of the one that already has this name.
-}
save : Layout -> String -> With a -> With a
save layout name settings =
    let
        arrangement =
            settings.layout

        saved =
            { name = name
            , base = layout
            , sizes = sizesOf layout arrangement
            , places = placesOf layout arrangement
            , tiles = tilesOf settings
            }

        replaced =
            if List.any (.name >> (==) name) arrangement.saved then
                List.map
                    (\one ->
                        if one.name == name then
                            saved

                        else
                            one
                    )
                    arrangement.saved

            else
                arrangement.saved ++ [ saved ]
    in
    { settings | layout = { arrangement | custom = Just saved, saved = replaced } }


{-| What is on the screen stays there.
-}
delete : String -> Arrangement -> Arrangement
delete name arrangement =
    { arrangement | saved = List.filter (.name >> (/=) name) arrangement.saved }


isSmall : Layout -> Bool
isSmall layout =
    layout == Small


sizesOf : Layout -> Arrangement -> Sizes
sizesOf layout { custom, large, large2, medium } =
    case ( custom, layout ) of
        ( Just { sizes }, _ ) ->
            sizes

        ( Nothing, Large ) ->
            large

        ( Nothing, Large2 ) ->
            large2

        _ ->
            medium


setSizes : Layout -> Sizes -> Arrangement -> Arrangement
setSizes layout sizes arrangement =
    case ( arrangement.custom, layout ) of
        ( Just custom, _ ) ->
            { arrangement | custom = Just { custom | sizes = sizes } }

        ( Nothing, Large ) ->
            { arrangement | large = sizes }

        ( Nothing, Large2 ) ->
            { arrangement | large2 = sizes }

        _ ->
            { arrangement | medium = sizes }


placesOf : Layout -> Arrangement -> Places
placesOf layout { custom, places } =
    case ( custom, places ) of
        ( Just saved, _ ) ->
            saved.places

        ( Nothing, Just chosen ) ->
            chosen

        ( Nothing, Nothing ) ->
            case layout of
                Large ->
                    { messages = LeftPanel, summary = LeftPanel }

                Large2 ->
                    { messages = RightPanel, summary = LeftPanel }

                _ ->
                    { messages = LeftPanel, summary = BottomPanel }


send : Layout -> Pane -> Panel -> Arrangement -> Arrangement
send layout pane panel arrangement =
    let
        before =
            placesOf layout arrangement

        after =
            case pane of
                Messages ->
                    { before | messages = panel }

                Summary ->
                    { before | summary = panel }
    in
    case arrangement.custom of
        Just custom ->
            { arrangement | custom = Just { custom | places = after } }

        Nothing ->
            { arrangement | places = Just after }


tilesOf : With a -> Tiles.Arrangements
tilesOf { tiles, layout } =
    layout.custom |> Maybe.map .tiles |> Maybe.withDefault tiles


setTiles : Tiles.Arrangements -> With a -> With a
setTiles tiles settings =
    let
        arrangement =
            settings.layout
    in
    case arrangement.custom of
        Just custom ->
            { settings | layout = { arrangement | custom = Just { custom | tiles = tiles } } }

        Nothing ->
            { settings | tiles = tiles }



-- PLACES


{-| `Whole` is all of a panel, whatever is in it.
-}
type Part
    = Toolbar
    | Map
    | TilesIn Panel
    | PaneOf Pane
    | BorderOf Border
    | Whole Panel


{-| The columns of the grid, and where each part is, in the styles that main.css reads. The parts that are not on the screen
are missing.
-}
type alias Geometry =
    { columns : String
    , parts : List ( Part, String )
    }


{-| What is in a panel, from top to bottom, or from left to right under the map. A panel is there for the tiles of planets
and those of fleets: the map does not change its size with what is selected.
-}
contents : Layout -> With a -> Panel -> List Part
contents layout settings panel =
    let
        tiles =
            tilesOf settings

        places =
            placesOf layout settings.layout
    in
    [ ( TilesIn panel, Tiles.uses panel tiles.planet || Tiles.uses panel tiles.fleet )
    , ( PaneOf Messages, places.messages == panel )
    , ( PaneOf Summary, places.summary == panel )
    ]
        |> List.filter Tuple.second
        |> List.map Tuple.first


geometry : Layout -> With a -> Geometry
geometry layout settings =
    let
        sizes =
            sizesOf layout settings.layout

        isLarge =
            layout == Large || layout == Large2

        ( left, right, below ) =
            ( contents layout settings LeftPanel, contents layout settings RightPanel, contents layout settings BottomPanel )

        most amount percent =
            "min(" ++ String.fromInt amount ++ "px, " ++ String.fromInt percent ++ "%)"

        lower =
            most sizes.below 50

        -- The rows are the toolbar, then the rest
        area first column =
            "--area: " ++ first ++ " / " ++ String.fromInt column ++ " / 3 / " ++ String.fromInt (column + 1) ++ "; "

        side =
            area
                (if isLarge then
                    "1"

                 else
                    "2"
                )

        center =
            area "2" 3

        box inset height =
            "--inset: " ++ inset ++ "; --height: " ++ height ++ "; "

        -- The first one takes the height that the others leave
        stack column list =
            let
                height one =
                    if one == PaneOf Messages then
                        most sizes.messages 40

                    else
                        most sizes.summary 50

                over one =
                    if one == PaneOf Messages then
                        OverMessages

                    else
                        OverSummary

                add ( index, one ) ( under, done ) =
                    if index == 0 then
                        ( under, ( one, side column ++ box ("0 0 calc(" ++ under ++ ") 0") "auto" ) :: done )

                    else
                        ( under ++ " + " ++ height one ++ " + " ++ border
                        , ( one, side column ++ box ("auto 0 calc(" ++ under ++ ") 0") (height one) )
                            :: ( BorderOf (over one), side column ++ box ("auto 0 calc(" ++ under ++ " + " ++ height one ++ ") 0") border )
                            :: done
                        )
            in
            list |> List.indexedMap Tuple.pair |> List.foldr add ( "0px", [] ) |> Tuple.second

        weight one =
            if one == PaneOf Messages then
                1

            else
                2

        beside list =
            let
                percent amount =
                    String.fromFloat (100 * amount / List.sum (List.map weight list)) ++ "%"

                add one ( start, done ) =
                    ( start + weight one
                    , ( one, center ++ box ("auto auto 0 " ++ percent start) lower ++ "--width: " ++ percent (weight one) ++ "; " ) :: done
                    )
            in
            List.foldl add ( 0, [] ) list |> Tuple.second

        when isThere list =
            if isThere then
                list

            else
                []

        isUsed =
            List.isEmpty >> not
    in
    { columns =
        String.join " "
            [ if isUsed left then
                most sizes.width (mostWidth (isUsed right)) ++ " " ++ border

              else
                "0 0"
            , "minmax(0, 1fr)"
            , if isUsed right then
                border ++ " " ++ most sizes.aside mostAside

              else
                "0 0"
            ]
    , parts =
        [ ( Toolbar
          , if isLarge then
                "--area: 1 / 3 / 2 / 4; "

            else
                "--area: 1 / 1 / 2 / 6; "
          )
        , ( Map
          , center
                ++ box
                    (if isUsed below then
                        "0 0 calc(" ++ lower ++ " + " ++ border ++ ") 0"

                     else
                        "0"
                    )
                    "auto"
          )
        ]
            ++ stack 1 left
            ++ stack 5 right
            ++ beside below
            ++ when (isUsed left) [ ( Whole LeftPanel, side 1 ++ box "0" "auto" ), ( BorderOf Beside, side 2 ++ box "0" "auto" ) ]
            ++ when (isUsed right) [ ( Whole RightPanel, side 5 ++ box "0" "auto" ), ( BorderOf BesideAside, side 4 ++ box "0" "auto" ) ]
            ++ when (isUsed below) [ ( Whole BottomPanel, center ++ box "auto 0 0 0" lower ), ( BorderOf OverBelow, center ++ box ("auto 0 " ++ lower ++ " 0") border ) ]
    }


border : String
border =
    "6px"


{-| In percents of the window: the map keeps a place between the two panels.
-}
mostWidth : Bool -> Int
mostWidth isBetween =
    if isBetween then
        40

    else
        70


mostAside : Int
mostAside =
    35


has : Part -> Geometry -> Bool
has wanted { parts } =
    List.any (Tuple.first >> (==) wanted) parts


{-| For the element that has the panes.
-}
attributes : Geometry -> List (Attribute msg)
attributes { columns } =
    [ class "layout", attribute "style" ("--columns: " ++ columns) ]


{-| For each part. Without a place, it is only on phones.
-}
part : Part -> Geometry -> List (Attribute msg)
part wanted { parts } =
    case List.filter (Tuple.first >> (==) wanted) parts of
        ( _, places ) :: _ ->
            [ class "layout-part", attribute "style" places ]

        [] ->
            [ class "md:hidden" ]



-- BORDERS


{-| At the right of the left panel, at the left of the right one, over the messages, over the summary, and over the panel
under the map.
-}
type Border
    = Beside
    | BesideAside
    | OverMessages
    | OverSummary
    | OverBelow


{-| `most` is the size of all the panes, once it is known.
-}
type alias Drag =
    { border : Border
    , start : Maybe Drag.Point
    , sizes : Sizes
    , most : Maybe { width : Float, height : Float }
    }


type Msg
    = Take Border
    | GotMost (Result Browser.Dom.Error Browser.Dom.Element)
    | Move Drag.Point
    | Drop
    | Step Border Int


{-| `isDone` is false while the player still moves a border.
-}
update : String -> Layout -> Msg -> With a -> Maybe Drag -> { arrangement : Arrangement, drag : Maybe Drag, cmd : Cmd Msg, isDone : Bool }
update id layout msg settings drag =
    let
        arrangement =
            settings.layout

        sizes =
            sizesOf layout arrangement

        isTogether panel =
            contents layout settings panel == [ TilesIn panel, PaneOf Messages, PaneOf Summary ]

        shape =
            { isTogether = isTogether LeftPanel || isTogether RightPanel
            , isBetween = not (List.isEmpty (contents layout settings RightPanel))
            }
    in
    case msg of
        Take taken ->
            { arrangement = arrangement
            , drag = Just { border = taken, start = Nothing, sizes = sizes, most = Nothing }
            , cmd = Browser.Dom.getElement id |> Task.attempt GotMost
            , isDone = False
            }

        GotMost (Ok { element }) ->
            { arrangement = arrangement, drag = Maybe.map (\one -> { one | most = Just { width = element.width, height = element.height } }) drag, cmd = Cmd.none, isDone = False }

        GotMost (Err _) ->
            { arrangement = arrangement, drag = drag, cmd = Cmd.none, isDone = False }

        Move point ->
            case drag of
                Just one ->
                    let
                        start =
                            Maybe.withDefault point one.start

                        by =
                            case one.border of
                                Beside ->
                                    round (point.x - start.x)

                                BesideAside ->
                                    round (start.x - point.x)

                                _ ->
                                    round (start.y - point.y)
                    in
                    { arrangement = setSizes layout (resize one.most shape one.border by one.sizes) arrangement
                    , drag = Just { one | start = Just start }
                    , cmd = Cmd.none
                    , isDone = False
                    }

                Nothing ->
                    { arrangement = arrangement, drag = Nothing, cmd = Cmd.none, isDone = False }

        Drop ->
            { arrangement = arrangement, drag = Nothing, cmd = Cmd.none, isDone = drag /= Nothing }

        Step moved by ->
            { arrangement = setSizes layout (resize Nothing shape moved by sizes) arrangement, drag = Nothing, cmd = Cmd.none, isDone = True }


{-| Every pane keeps a least size. `isTogether` is for tiles, messages and summary in one panel, as in the Large layout: the
border over the messages leaves the summary as it is, and the one over the summary takes from the messages. `isBetween` is for
a map that has a panel at each side.
-}
resize : Maybe { width : Float, height : Float } -> { isTogether : Bool, isBetween : Bool } -> Border -> Int -> Sizes -> Sizes
resize most { isTogether, isBetween } moved by sizes =
    let
        limit percent get value =
            most |> Maybe.map (\all -> min (floor (toFloat percent * get all / 100)) value) |> Maybe.withDefault value
    in
    case moved of
        Beside ->
            { sizes | width = max least.width (limit (mostWidth isBetween) .width (sizes.width + by)) }

        BesideAside ->
            { sizes | aside = max least.aside (limit mostAside .width (sizes.aside + by)) }

        OverMessages ->
            { sizes | messages = max least.messages (limit 40 .height (sizes.messages + by)) }

        OverBelow ->
            { sizes | below = max least.below (limit 50 .height (sizes.below + by)) }

        OverSummary ->
            let
                summary =
                    max least.summary (limit 50 .height (sizes.summary + by))
            in
            if isTogether then
                { sizes | summary = summary, messages = max least.messages (sizes.messages + sizes.summary - summary) }

            else
                { sizes | summary = summary }


least : Sizes
least =
    { width = 210, messages = 110, summary = 90, aside = 210, below = 90 }


viewBorder : Layout -> Arrangement -> Geometry -> Border -> Html Msg
viewBorder layout arrangement places shown =
    let
        sizes =
            sizesOf layout arrangement

        vertical =
            { orientation = "vertical", cursor = "cursor-col-resize" }

        horizontal =
            { orientation = "horizontal", cursor = "cursor-row-resize" }

        ( { orientation, cursor }, { name, size }, keys ) =
            case shown of
                Beside ->
                    ( vertical, { name = "Border of the left panel", size = sizes.width }, ( "ArrowRight", "ArrowLeft" ) )

                BesideAside ->
                    ( vertical, { name = "Border of the right panel", size = sizes.aside }, ( "ArrowLeft", "ArrowRight" ) )

                OverMessages ->
                    ( horizontal, { name = "Border of the messages", size = sizes.messages }, ( "ArrowUp", "ArrowDown" ) )

                OverSummary ->
                    ( horizontal, { name = "Border of the summary", size = sizes.summary }, ( "ArrowUp", "ArrowDown" ) )

                OverBelow ->
                    ( horizontal, { name = "Border of the bottom panel", size = sizes.below }, ( "ArrowUp", "ArrowDown" ) )

        step key =
            if key == Tuple.first keys then
                Decode.succeed 20

            else if key == Tuple.second keys then
                Decode.succeed -20

            else
                Decode.fail "another key"
    in
    if has (BorderOf shown) places then
        div
            ([ class "max-md:hidden bg-base-300 hover:bg-primary focus-visible:bg-primary outline-none"
             , class cursor
             , tabindex 0
             , attribute "role" "separator"
             , attribute "aria-orientation" orientation
             , attribute "aria-label" name
             , attribute "aria-valuenow" (String.fromInt size)
             , custom "keydown" (Decode.field "key" Decode.string |> Decode.andThen step |> Decode.map (\by -> { message = Step shown by, stopPropagation = True, preventDefault = True }))
             ]
                ++ part (BorderOf shown) places
                ++ Drag.handle { start = Take shown, move = Move, end = Drop, cancel = Drop }
            )
            []

    else
        text ""


viewCover : Maybe Drag -> Html Msg
viewCover drag =
    case drag of
        Just one ->
            Drag.cover
                { move = Move
                , end = Drop
                , cancel = Drop
                , cursor =
                    if one.border == Beside || one.border == BesideAside then
                        "cursor-col-resize"

                    else
                        "cursor-row-resize"
                }

        Nothing ->
            text ""



-- STORAGE


names : List ( String, Layout )
names =
    [ ( "large", Large ), ( "large2", Large2 ), ( "medium", Medium ), ( "small", Small ) ]


panelNames : List ( String, Panel )
panelNames =
    [ ( "left", LeftPanel ), ( "right", RightPanel ), ( "bottom", BottomPanel ) ]


nameOf : List ( String, a ) -> a -> Encode.Value
nameOf list value =
    list |> List.filter (Tuple.second >> (==) value) |> List.head |> Maybe.map (Tuple.first >> Encode.string) |> Maybe.withDefault Encode.null


named : List ( String, a ) -> Decoder a
named list =
    Decode.string
        |> Decode.andThen
            (\wanted ->
                list |> List.filter (Tuple.first >> (==) wanted) |> List.head |> Maybe.map (Tuple.second >> Decode.succeed) |> Maybe.withDefault (Decode.fail "another name")
            )


encode : Arrangement -> Encode.Value
encode { chosen, places, custom, saved, toolbar, large, large2, medium } =
    let
        maybe encoder =
            Maybe.map encoder >> Maybe.withDefault Encode.null

        encodeSizes one =
            Encode.object
                [ ( "width", Encode.int one.width )
                , ( "messages", Encode.int one.messages )
                , ( "summary", Encode.int one.summary )
                , ( "aside", Encode.int one.aside )
                , ( "below", Encode.int one.below )
                ]

        encodePlaces one =
            Encode.object [ ( "messages", nameOf panelNames one.messages ), ( "summary", nameOf panelNames one.summary ) ]

        encodeSaved one =
            Encode.object
                [ ( "name", Encode.string one.name )
                , ( "base", nameOf names one.base )
                , ( "sizes", encodeSizes one.sizes )
                , ( "places", encodePlaces one.places )
                , ( "tiles", Tiles.encode one.tiles )
                ]
    in
    Encode.object
        [ ( "chosen", maybe (nameOf names) chosen )
        , ( "places", maybe encodePlaces places )
        , ( "custom", maybe encodeSaved custom )
        , ( "saved", Encode.list encodeSaved saved )
        , ( "toolbar", Encode.bool toolbar )
        , ( "large", encodeSizes large )
        , ( "large2", encodeSizes large2 )
        , ( "medium", encodeSizes medium )
        ]


{-| Version 0.2.0 did not have all of it: `below` was the height of the summary. What cannot be read is as at the beginning,
and does not lose the other layouts of the player.
-}
decoder : Decoder Arrangement
decoder =
    let
        size name =
            Decode.field name Decode.int |> Decode.map (clamp 90 4000)

        sizes first =
            Decode.map5 Sizes
                (size "width")
                (size "messages")
                (size "summary")
                (Decode.oneOf [ size "aside", Decode.succeed first.aside ])
                (Decode.oneOf [ size "below", size "summary" ])

        places =
            Decode.map2 Places (Decode.field "messages" (named panelNames)) (Decode.field "summary" (named panelNames))

        saved =
            Decode.map5 Saved
                (Decode.field "name" Decode.string)
                (Decode.field "base" (named names))
                (Decode.field "sizes" (sizes init.large))
                (Decode.field "places" places)
                (Decode.field "tiles" Tiles.decoder)

        optional name one =
            Decode.oneOf [ Decode.field name (Decode.maybe one), Decode.succeed Nothing ]
    in
    Decode.map8 Arrangement
        (optional "chosen" (named names))
        (optional "places" places)
        (optional "custom" saved)
        (optional "saved" (Decode.list (Decode.maybe saved)) |> Decode.map (Maybe.withDefault [] >> List.filterMap Basics.identity))
        (Decode.field "toolbar" Decode.bool)
        (Decode.field "large" (sizes init.large))
        (optional "large2" (sizes init.large2) |> Decode.map (Maybe.withDefault init.large2))
        (Decode.field "medium" (sizes init.medium))
