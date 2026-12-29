module Tiles exposing (Arrangement, Arrangements, Content, Drag, Msg(..), Panel(..), Side(..), Tile(..), decoder, direction, encode, init, moveTo, name, panelId, panelOf, send, sendAllHome, step, targetPanel, tilesOf, toggle, update, uses, view, viewCover)

{-| The tiles of the command pane, as in the original: the player collapses them, and moves them by their title in two
columns (PlanetClick in planetui.c). A narrow pane shows the second column under the first one. The player also sends them to
the panels at the right of the map and under it, that the original does not have.
-}

import Browser.Dom
import Drag
import Html exposing (Attribute, Html, button, div, h2, h3, text)
import Html.Attributes exposing (attribute, class, classList, id, type_)
import Html.Events exposing (custom, onClick)
import Html.Keyed
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Task


type Tile
    = Identity
    | Minerals
    | Status
    | Orbit
    | Production
    | Starbase
    | Location
    | Waypoints
    | WaypointTask
    | FuelAndCargo
    | Composition
    | OtherFleets


{-| Each tile is in one of the lists: the two columns at the left of the map, the panel at its right, and the one under it.
-}
type alias Arrangement =
    { left : List Tile
    , right : List Tile
    , aside : List Tile
    , below : List Tile
    , collapsed : List Tile
    }


type alias Arrangements =
    { planet : Arrangement
    , fleet : Arrangement
    }


{-| Those of the original (rgtilePlanet and rgtileShip in globalsui.c).
-}
init : Arrangements
init =
    { planet = { left = [ Identity, Minerals, Status ], right = [ Orbit, Production, Starbase ], aside = [], below = [], collapsed = [] }
    , fleet = { left = [ Identity, Location, Waypoints, WaypointTask ], right = [ FuelAndCargo, Composition, OtherFleets ], aside = [], below = [], collapsed = [] }
    }


type Side
    = Left
    | Right
    | Aside
    | Below


{-| Around the map.
-}
type Panel
    = LeftPanel
    | RightPanel
    | BottomPanel


{-| Before another tile, or at the end of the column.
-}
type alias Target =
    { side : Side
    , before : Maybe Tile
    }


{-| The tile that the player moves. `boxes` are the places of the tiles on the screen when they took it: they come
a little later, and the tile can already be somewhere (`at`), or dropped. `target` is Nothing until it moves.
-}
type alias Drag =
    { tile : Tile
    , boxes : List ( Place, Box )
    , at : Maybe Drag.Point
    , isDropped : Bool
    , target : Maybe Target
    }


type Place
    = Column Side
    | Of Side Tile


type alias Box =
    { left : Float, right : Float, top : Float, bottom : Float }


type Msg
    = Toggle Tile
    | Step Tile Direction
    | Take Tile
    | GotBoxes (Result Browser.Dom.Error (List ( Place, Box )))
    | Move Drag.Point
    | Drop
    | Cancel
    | Ignored


type Direction
    = Up
    | Down
    | ToLeft
    | ToRight



-- UPDATE


toggle : Tile -> Arrangement -> Arrangement
toggle tile arrangement =
    { arrangement
        | collapsed =
            if List.member tile arrangement.collapsed then
                List.filter ((/=) tile) arrangement.collapsed

            else
                tile :: arrangement.collapsed
    }


moveTo : Target -> Tile -> Arrangement -> Arrangement
moveTo { side, before } tile arrangement =
    let
        without =
            List.filter ((/=) tile)

        place list =
            case list of
                [] ->
                    [ tile ]

                first :: rest ->
                    if Just first == before then
                        tile :: list

                    else
                        first :: place rest

        put here list =
            if here == side then
                place (without list)

            else
                without list
    in
    if before == Just tile then
        arrangement

    else
        { arrangement
            | left = put Left arrangement.left
            , right = put Right arrangement.right
            , aside = put Aside arrangement.aside
            , below = put Below arrangement.below
        }


panelOf : Tile -> Arrangement -> Panel
panelOf tile { aside, below } =
    if List.member tile aside then
        RightPanel

    else if List.member tile below then
        BottomPanel

    else
        LeftPanel


{-| At its end. At the left, in the column where the tile was at the beginning.
-}
send : Panel -> Tile -> Arrangement -> Arrangement
send panel tile arrangement =
    if panelOf tile arrangement == panel then
        arrangement

    else
        moveTo
            { side =
                case panel of
                    LeftPanel ->
                        if List.member tile (init.planet.right ++ init.fleet.right) then
                            Right

                        else
                            Left

                    RightPanel ->
                        Aside

                    BottomPanel ->
                        Below
            , before = Nothing
            }
            tile
            arrangement


sendAllHome : Arrangement -> Arrangement
sendAllHome arrangement =
    List.foldl (send LeftPanel) arrangement (arrangement.aside ++ arrangement.below)


uses : Panel -> Arrangement -> Bool
uses panel { left, right, aside, below } =
    case panel of
        LeftPanel ->
            not (List.isEmpty left && List.isEmpty right)

        RightPanel ->
            not (List.isEmpty aside)

        BottomPanel ->
            not (List.isEmpty below)


tilesOf : Arrangement -> List Tile
tilesOf { left, right, aside, below } =
    left ++ right ++ aside ++ below


{-| With the keys. After the end of the first column comes the second one: a narrow pane shows them so. Then come the other
panels that have tiles.
-}
step : Direction -> Tile -> Arrangement -> Arrangement
step towards tile arrangement =
    let
        columns =
            [ ( Left, arrangement.left ), ( Right, arrangement.right ) ]
                ++ List.filter (Tuple.second >> List.isEmpty >> not) [ ( Aside, arrangement.aside ), ( Below, arrangement.below ) ]

        indexOf test list =
            list |> List.indexedMap Tuple.pair |> List.filter (Tuple.second >> test) |> List.head |> Maybe.map Tuple.first |> Maybe.withDefault 0

        at place list =
            if place < 0 then
                Nothing

            else
                List.drop place list |> List.head

        here =
            indexOf (Tuple.second >> List.member tile) columns

        ( side, column ) =
            at here columns |> Maybe.withDefault ( Left, arrangement.left )

        index =
            indexOf ((==) tile) column

        beside by before =
            at (here + by) columns |> Maybe.map (\( other, list ) -> { side = other, before = before list })

        target =
            case towards of
                Up ->
                    if index > 0 then
                        Just { side = side, before = at (index - 1) column }

                    else
                        beside -1 (always Nothing)

                Down ->
                    if index < List.length column - 1 then
                        Just { side = side, before = at (index + 2) column }

                    else
                        beside 1 List.head

                ToLeft ->
                    beside -1 (at index)

                ToRight ->
                    beside 1 (at index)
    in
    target |> Maybe.map (\to -> moveTo to tile arrangement) |> Maybe.withDefault arrangement


update : Msg -> Arrangement -> Maybe Drag -> { arrangement : Arrangement, drag : Maybe Drag, cmd : Cmd Msg }
update msg arrangement drag =
    let
        unchanged =
            { arrangement = arrangement, drag = drag, cmd = Cmd.none }
    in
    case msg of
        Toggle tile ->
            { unchanged | arrangement = toggle tile arrangement }

        -- The browser takes the focus away from what moves in the page
        Step tile towards ->
            { unchanged | arrangement = step towards tile arrangement, cmd = Browser.Dom.focus (gripId tile) |> Task.attempt (always Ignored) }

        Take tile ->
            { unchanged | drag = Just { tile = tile, boxes = [], at = Nothing, isDropped = False, target = Nothing }, cmd = measure arrangement }

        GotBoxes (Ok boxes) ->
            case drag of
                Just one ->
                    let
                        measured =
                            { one | boxes = boxes, target = Maybe.andThen (\point -> targetAt point boxes) one.at }
                    in
                    if one.isDropped then
                        { unchanged | arrangement = drop measured arrangement, drag = Nothing }

                    else
                        { unchanged | drag = Just measured }

                Nothing ->
                    unchanged

        GotBoxes (Err _) ->
            { unchanged | drag = Nothing }

        Move point ->
            { unchanged | drag = Maybe.map (\one -> { one | at = Just point, target = targetAt point one.boxes }) drag }

        Drop ->
            case drag of
                Just one ->
                    if List.isEmpty one.boxes then
                        { unchanged | drag = Just { one | isDropped = True } }

                    else
                        { unchanged | arrangement = drop one arrangement, drag = Nothing }

                Nothing ->
                    unchanged

        Cancel ->
            { unchanged | drag = Nothing }

        Ignored ->
            unchanged


drop : Drag -> Arrangement -> Arrangement
drop { tile, target } arrangement =
    target |> Maybe.map (\to -> moveTo to tile arrangement) |> Maybe.withDefault arrangement


{-| What is not on the screen has no size.
-}
measure : Arrangement -> Cmd Msg
measure arrangement =
    let
        box place =
            boxOf (placeId place)
                |> Task.andThen
                    (\found ->
                        -- The left panel without tiles
                        if place == Column Left && found.right <= found.left then
                            boxOf (panelId LeftPanel)

                        else
                            Task.succeed found
                    )
                |> Task.map (Tuple.pair place)

        boxOf wanted =
            Browser.Dom.getElement wanted
                |> Task.map (\{ element } -> { left = element.x, right = element.x + element.width, top = element.y, bottom = element.y + element.height })
                |> Task.onError (always (Task.succeed { left = 0, right = 0, top = 0, bottom = 0 }))
    in
    [ ( Left, arrangement.left ), ( Right, arrangement.right ), ( Aside, arrangement.aside ), ( Below, arrangement.below ) ]
        |> List.concatMap (\( side, tiles ) -> Column side :: List.map (Of side) tiles)
        |> List.map box
        |> Task.sequence
        |> Task.map (List.filter (\( _, { left, right } ) -> right > left))
        |> Task.attempt GotBoxes


{-| In the nearest column, before the first tile that has its middle under the pointer. The tiles under the map are also one
beside the other.
-}
targetAt : Drag.Point -> List ( Place, Box ) -> Maybe Target
targetAt { x, y } boxes =
    let
        away low high value =
            max 0 (max (low - value) (value - high))

        column ( place, box ) =
            case place of
                Column side ->
                    Just ( away box.left box.right x + away box.top box.bottom y, side )

                Of _ _ ->
                    Nothing

        isBefore side box =
            if side == Below then
                y < box.top || (y < box.bottom && x < (box.left + box.right) / 2)

            else
                y < (box.top + box.bottom) / 2

        under side ( place, box ) =
            case place of
                Of here tile ->
                    if here == side && isBefore side box then
                        Just tile

                    else
                        Nothing

                Column _ ->
                    Nothing
    in
    boxes
        |> List.filterMap column
        |> List.sortBy Tuple.first
        |> List.head
        |> Maybe.map (\( _, side ) -> { side = side, before = List.filterMap (under side) boxes |> List.head })


{-| Where the tile goes if the player drops it now.
-}
targetPanel : Maybe Drag -> Maybe Panel
targetPanel drag =
    drag
        |> Maybe.andThen .target
        |> Maybe.map
            (\{ side } ->
                case side of
                    Aside ->
                        RightPanel

                    Below ->
                        BottomPanel

                    _ ->
                        LeftPanel
            )



-- VIEW


type alias Content msg =
    { title : String
    , main : Bool
    , content : Html msg
    }


type alias Config msg =
    { toMsg : Msg -> msg
    , drag : Maybe Drag
    , handle : Tile -> List (Attribute msg)
    }


{-| The tiles of one of the panels. `main` is for the title of the whole pane. `content` gives what is in each tile. `handle`
is for the title of a tile, over what it does here.
-}
view : Config msg -> Panel -> Arrangement -> (Tile -> Content msg) -> Html msg
view { toMsg, drag, handle } panel arrangement content =
    let
        target =
            Maybe.andThen .target drag

        column look side tiles =
            Html.Keyed.node "div"
                (look ++ [ class "gap-1 min-h-4 min-w-0" ])
                (List.map (\tile -> ( name tile, viewTile toMsg (handle tile) drag arrangement tile (content tile) )) tiles
                    ++ (if target == Just { side = side, before = Nothing } then
                            [ ( "end", div [ class "h-1 min-w-10 bg-primary" ] [] ) ]

                        else
                            []
                       )
                )

        columnAtLeft side =
            column [ id (placeId (Column side)), class "flex flex-col" ] side
    in
    case panel of
        LeftPanel ->
            div [ class "@container" ]
                [ div [ class "grid grid-cols-1 @min-[25rem]:grid-cols-2 gap-1 items-start text-sm" ]
                    [ columnAtLeft Left arrangement.left, columnAtLeft Right arrangement.right ]
                ]

        RightPanel ->
            column [ class "flex flex-col text-sm" ] Aside arrangement.aside

        BottomPanel ->
            column [ class "grid grid-cols-[repeat(auto-fill,minmax(13rem,1fr))] items-start text-sm" ] Below arrangement.below


{-| Over the whole page.
-}
viewCover : Maybe Drag -> Html Msg
viewCover drag =
    if drag == Nothing then
        text ""

    else
        Drag.cover { move = Move, end = Drop, cancel = Cancel, cursor = "cursor-grabbing" }


viewTile : (Msg -> msg) -> List (Attribute msg) -> Maybe Drag -> Arrangement -> Tile -> Content msg -> Html msg
viewTile toMsg handle drag { collapsed } tile { title, main, content } =
    let
        isOpen =
            not (List.member tile collapsed)

        heading =
            if main then
                h2

            else
                h3
    in
    div
        [ id (placeId (Of Left tile))
        , attribute "role" "group"
        , attribute "aria-label" title
        , class "border border-base-content/25 bg-base-200 min-w-0"
        , classList
            [ ( "opacity-50", Maybe.map .tile drag == Just tile )
            , ( "shadow-[0_-4px_0_0_var(--color-primary)]", (drag |> Maybe.andThen .target |> Maybe.andThen .before) == Just tile )
            ]
        ]
        [ div handle
            [ div
                [ class "flex items-center bg-base-300 cursor-grab select-none"
                , Drag.onMouseDown (toMsg (Take tile))
                ]
                [ Html.map toMsg
                    (button
                        ([ type_ "button"
                         , id (gripId tile)
                         , class "shrink-0 px-1 self-stretch cursor-grab opacity-50 hover:opacity-100 focus-visible:opacity-100"
                         , attribute "aria-label" ("Move " ++ title)
                         , custom "keydown" (stepKey tile)
                         ]
                            ++ Drag.handle { start = Take tile, move = Move, end = Drop, cancel = Cancel }
                        )
                        [ text "⠿" ]
                    )
                , heading [ class "grow min-w-0 truncate font-bold py-px" ] [ text title ]
                , button
                    [ type_ "button"
                    , class "shrink-0 w-6 self-stretch cursor-pointer opacity-70 hover:opacity-100 pointer-coarse:w-10"
                    , attribute "aria-label"
                        (if isOpen then
                            "Collapse " ++ title

                         else
                            "Expand " ++ title
                        )
                    , attribute "aria-expanded"
                        (if isOpen then
                            "true"

                         else
                            "false"
                        )
                    , Drag.notFromHere (toMsg Ignored)
                    , onClick (toMsg (Toggle tile))
                    ]
                    [ text
                        (if isOpen then
                            "▾"

                         else
                            "▸"
                        )
                    ]
                ]
            ]
        , if isOpen then
            div [ class "p-1.5 empty:hidden" ] [ content ]

          else
            text ""
        ]


{-| The arrows move the tile, and nothing else.
-}
stepKey : Tile -> Decoder { message : Msg, stopPropagation : Bool, preventDefault : Bool }
stepKey tile =
    Decode.field "key" Decode.string
        |> Decode.andThen (direction >> Maybe.map Decode.succeed >> Maybe.withDefault (Decode.fail "another key"))
        |> Decode.map (\towards -> { message = Step tile towards, stopPropagation = True, preventDefault = True })


direction : String -> Maybe Direction
direction key =
    case key of
        "ArrowUp" ->
            Just Up

        "ArrowDown" ->
            Just Down

        "ArrowLeft" ->
            Just ToLeft

        "ArrowRight" ->
            Just ToRight

        _ ->
            Nothing


placeId : Place -> String
placeId place =
    case place of
        Column Left ->
            "tiles-left"

        Column Right ->
            "tiles-right"

        -- All of the panel, also when it has no tile yet
        Column Aside ->
            panelId RightPanel

        Column Below ->
            panelId BottomPanel

        Of _ tile ->
            "tile-" ++ name tile


panelId : Panel -> String
panelId panel =
    case panel of
        LeftPanel ->
            "panel-left"

        RightPanel ->
            "panel-right"

        BottomPanel ->
            "panel-bottom"


gripId : Tile -> String
gripId tile =
    "grip-" ++ name tile



-- STORAGE


name : Tile -> String
name tile =
    case tile of
        Identity ->
            "identity"

        Minerals ->
            "minerals"

        Status ->
            "status"

        Orbit ->
            "orbit"

        Production ->
            "production"

        Starbase ->
            "starbase"

        Location ->
            "location"

        Waypoints ->
            "waypoints"

        WaypointTask ->
            "task"

        FuelAndCargo ->
            "cargo"

        Composition ->
            "composition"

        OtherFleets ->
            "others"


encode : Arrangements -> Encode.Value
encode { planet, fleet } =
    let
        tiles =
            Encode.list (name >> Encode.string)

        one { left, right, aside, below, collapsed } =
            Encode.object [ ( "left", tiles left ), ( "right", tiles right ), ( "aside", tiles aside ), ( "below", tiles below ), ( "collapsed", tiles collapsed ) ]
    in
    Encode.object [ ( "planet", one planet ), ( "fleet", one fleet ) ]


decoder : Decoder Arrangements
decoder =
    Decode.map2 Arrangements
        (Decode.field "planet" (complete init.planet))
        (Decode.field "fleet" (complete init.fleet))


{-| Each tile must be there once, also those that another version of the client did not have.
-}
complete : Arrangement -> Decoder Arrangement
complete first =
    let
        known =
            first.left ++ first.right

        read field =
            Decode.oneOf [ Decode.field field (Decode.list Decode.string), Decode.succeed [] ]
                |> Decode.map (List.filterMap (\wanted -> known |> List.filter (name >> (==) wanted) |> List.head) >> once)

        once =
            List.foldl
                (\tile list ->
                    if List.member tile list then
                        list

                    else
                        list ++ [ tile ]
                )
                []

        all left right aside below collapsed =
            let
                without others =
                    List.filter (\tile -> not (List.member tile others))

                ( atRight, atSide ) =
                    ( without left right, without (left ++ right) aside )

                under =
                    without (left ++ right ++ aside) below

                new =
                    without (left ++ right ++ aside ++ below)
            in
            { left = left ++ new first.left, right = atRight ++ new first.right, aside = atSide, below = under, collapsed = collapsed }
    in
    Decode.map5 all (read "left") (read "right") (read "aside") (read "below") (read "collapsed")
