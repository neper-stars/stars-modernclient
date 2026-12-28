module Tiles exposing (Arrangement, Arrangements, Content, Drag, Msg(..), Side(..), Tile(..), decoder, direction, encode, init, moveTo, step, toggle, update, view)

{-| The tiles of the command pane, as in the original: the player collapses them, and moves them by their title in two
columns (PlanetClick in planetui.c). A narrow pane shows the second column under the first one.
-}

import Browser.Dom
import Drag
import Html exposing (Html, button, div, h2, h3, text)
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


{-| Each tile is in one of the columns.
-}
type alias Arrangement =
    { left : List Tile
    , right : List Tile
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
    { planet = { left = [ Identity, Minerals, Status ], right = [ Orbit, Production, Starbase ], collapsed = [] }
    , fleet = { left = [ Identity, Location, Waypoints, WaypointTask ], right = [ FuelAndCargo, Composition, OtherFleets ], collapsed = [] }
    }


type Side
    = Left
    | Right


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
        { arrangement | left = put Left arrangement.left, right = put Right arrangement.right }


{-| With the keys. After the end of the first column comes the second one: a narrow pane shows them so.
-}
step : Direction -> Tile -> Arrangement -> Arrangement
step towards tile arrangement =
    let
        ( side, column, other ) =
            if List.member tile arrangement.left then
                ( Left, arrangement.left, arrangement.right )

            else
                ( Right, arrangement.right, arrangement.left )

        index =
            column |> List.indexedMap Tuple.pair |> List.filter (Tuple.second >> (==) tile) |> List.head |> Maybe.map Tuple.first |> Maybe.withDefault 0

        at place list =
            List.drop place list |> List.head

        target =
            case towards of
                Up ->
                    if index > 0 then
                        Just { side = side, before = at (index - 1) column }

                    else if side == Right then
                        Just { side = Left, before = Nothing }

                    else
                        Nothing

                Down ->
                    if index < List.length column - 1 then
                        Just { side = side, before = at (index + 2) column }

                    else if side == Left then
                        Just { side = Right, before = List.head other }

                    else
                        Nothing

                ToLeft ->
                    if side == Right then
                        Just { side = Left, before = at index other }

                    else
                        Nothing

                ToRight ->
                    if side == Left then
                        Just { side = Right, before = at index other }

                    else
                        Nothing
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


measure : Arrangement -> Cmd Msg
measure { left, right } =
    let
        box place =
            Browser.Dom.getElement (placeId place)
                |> Task.map (\{ element } -> ( place, { left = element.x, right = element.x + element.width, top = element.y, bottom = element.y + element.height } ))
    in
    (Column Left :: Column Right :: List.map (Of Left) left ++ List.map (Of Right) right)
        |> List.map box
        |> Task.sequence
        |> Task.attempt GotBoxes


{-| In the nearest column, before the first tile that has its middle under the pointer.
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

        under side ( place, box ) =
            case place of
                Of here tile ->
                    if here == side && y < (box.top + box.bottom) / 2 then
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



-- VIEW


type alias Content msg =
    { title : String
    , main : Bool
    , content : Html msg
    }


{-| `main` is for the title of the whole pane. `content` gives what is in each tile.
-}
view : (Msg -> msg) -> Maybe Drag -> Arrangement -> (Tile -> Content msg) -> Html msg
view toMsg drag arrangement content =
    let
        target =
            Maybe.andThen .target drag

        column side tiles =
            Html.Keyed.node "div"
                [ id (placeId (Column side)), class "flex flex-col gap-1 min-h-4 min-w-0" ]
                (List.map (\tile -> ( name tile, viewTile toMsg drag arrangement tile (content tile) )) tiles
                    ++ (if target == Just { side = side, before = Nothing } then
                            [ ( "end", div [ class "h-1 bg-primary" ] [] ) ]

                        else
                            []
                       )
                )
    in
    div [ class "@container" ]
        [ div [ class "grid grid-cols-1 @min-[25rem]:grid-cols-2 gap-1 items-start text-sm" ]
            [ column Left arrangement.left, column Right arrangement.right ]
        , if drag == Nothing then
            text ""

          else
            Html.map toMsg (Drag.cover { move = Move, end = Drop, cancel = Cancel, cursor = "cursor-grabbing" })
        ]


viewTile : (Msg -> msg) -> Maybe Drag -> Arrangement -> Tile -> Content msg -> Html msg
viewTile toMsg drag { collapsed } tile { title, main, content } =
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

        Of _ tile ->
            "tile-" ++ name tile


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

        one { left, right, collapsed } =
            Encode.object [ ( "left", tiles left ), ( "right", tiles right ), ( "collapsed", tiles collapsed ) ]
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
            Decode.field field (Decode.list Decode.string)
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

        all left right collapsed =
            let
                alone =
                    List.filter (\tile -> not (List.member tile left)) right

                isNew tile =
                    not (List.member tile (left ++ alone))
            in
            { left = left ++ List.filter isNew first.left, right = alone ++ List.filter isNew first.right, collapsed = collapsed }
    in
    Decode.map3 all (read "left") (read "right") (read "collapsed")
