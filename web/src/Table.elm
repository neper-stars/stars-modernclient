module Table exposing (Column, Key(..), Menu, Msg, Sort, State, amount, decoder, encode, isShown, sortRows, sortedBy, thenBy, update, view, words)

{-| The tables of the reports. A click on the name of a column sorts by it, another click reverses the order, and rows that
are equal keep the order of the sort before (SortReportCache in reportui.c of the original). The right button on the name opens
the menu of the original, that also hides columns. The first column is a link, and stays when the table scrolls.
-}

import Browser.Dom
import Html exposing (Html, button, div, hr, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, class, classList, id, scope, style, tabindex, title, type_)
import Html.Events exposing (on, onClick, preventDefaultOn, stopPropagationOn)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Task


{-| `before` is the sort of the rows that are equal, and `hidden` the names of the columns that the player does not want.
-}
type alias State =
    { sort : Sort
    , before : Maybe Sort
    , hidden : List String
    }


{-| `column` is the name of the column, and `part` what counts in it, empty for all.
-}
type alias Sort =
    { column : String
    , part : String
    , descending : Bool
    }


{-| The menu of a column, at this place of the window. `at` is the item that has the focus.
-}
type alias Menu =
    { column : String
    , place : Place
    , at : Int
    }


type alias Place =
    { x : Float, y : Float }


type Msg
    = SortBy Sort
    | Hide String
    | Show String
    | Open String Place
    | MoveInMenu Int Int
    | Close
    | Ignored


sortedBy : String -> State
sortedBy column =
    { sort = { column = column, part = "", descending = False }, before = Nothing, hidden = [] }


update : Msg -> State -> Maybe Menu -> { state : State, menu : Maybe Menu, cmd : Cmd Msg }
update msg state menu =
    case msg of
        SortBy sort ->
            { state = thenBy sort state, menu = Nothing, cmd = Cmd.none }

        Hide column ->
            { state = { state | hidden = column :: List.filter ((/=) column) state.hidden }, menu = Nothing, cmd = Cmd.none }

        Show column ->
            { state = { state | hidden = List.filter ((/=) column) state.hidden }, menu = Nothing, cmd = Cmd.none }

        Open column place ->
            { state = state, menu = Just { column = column, place = place, at = 0 }, cmd = focus menuId }

        MoveInMenu count by ->
            let
                at =
                    menu |> Maybe.map (\one -> modBy (max 1 count) (one.at + by)) |> Maybe.withDefault 0
            in
            { state = state, menu = Maybe.map (\one -> { one | at = at }) menu, cmd = focus (itemId at) }

        Close ->
            { state = state, menu = Nothing, cmd = Cmd.none }

        Ignored ->
            { state = state, menu = menu, cmd = Cmd.none }


focus : String -> Cmd Msg
focus name =
    Browser.Dom.focus name |> Task.attempt (always Ignored)


{-| The present sort becomes the one of the equal rows.
-}
thenBy : Sort -> State -> State
thenBy sort state =
    if sort.column == state.sort.column && sort.part == state.sort.part then
        { state | sort = sort }

    else
        { state | sort = sort, before = Just state.sort }


isShown : State -> String -> Bool
isShown { hidden } name =
    not (List.member name hidden)



-- COLUMNS


{-| `parts` are what the player can sort by, instead of the whole. What is clicked in the cells is a `click`.
-}
type alias Column row click =
    { name : String
    , description : String
    , numeric : Bool
    , key : row -> Key
    , parts : List ( String, row -> Key )
    , cell : row -> List (Html click)
    }


type Key
    = Amount Int
    | Word String


words : String -> String -> (row -> String) -> Column row click
words name description get =
    { name = name, description = description, numeric = False, key = get >> Word, parts = [], cell = \row -> [ text (get row) ] }


amount : String -> String -> (row -> Int) -> (Int -> String) -> Column row click
amount name description get format =
    { name = name, description = description, numeric = True, key = get >> Amount, parts = [], cell = \row -> [ text (format (get row)) ] }


sortRows : List (Column row click) -> State -> List row -> List row
sortRows columns { sort, before } =
    let
        keyOf { column, part } =
            columns
                |> List.filter (\one -> one.name == column)
                |> List.head
                |> Maybe.map (\one -> one.parts |> List.filter (Tuple.first >> (==) part) |> List.head |> Maybe.map Tuple.second |> Maybe.withDefault one.key)

        compareBy one =
            case keyOf one of
                Just key ->
                    \a b ->
                        if one.descending then
                            compareKeys (key b) (key a)

                        else
                            compareKeys (key a) (key b)

                Nothing ->
                    \_ _ -> EQ

        first =
            compareBy sort

        second =
            before |> Maybe.map compareBy |> Maybe.withDefault (\_ _ -> EQ)
    in
    List.sortWith
        (\a b ->
            case first a b of
                EQ ->
                    second a b

                order ->
                    order
        )


compareKeys : Key -> Key -> Order
compareKeys a b =
    case ( a, b ) of
        ( Amount x, Amount y ) ->
            compare x y

        ( Word x, Word y ) ->
            compare (String.toLower x) (String.toLower y)

        ( Amount _, Word _ ) ->
            LT

        ( Word _, Amount _ ) ->
            GT



-- VIEW


{-| `select` is for the first column, and `action` a button for each row, that has the name of the action. `window` is the size
of the window, where the menu must fit.
-}
type alias Config row click msg =
    { change : Msg -> msg
    , click : click -> msg
    , select : row -> msg
    , action : Maybe ( String, row -> msg )
    , window : { width : Float, height : Float }
    }


view : Config row click msg -> List (Column row click) -> List row -> State -> Maybe Menu -> Html msg
view config columns rows state menu =
    let
        -- The first one cannot be hidden
        shown =
            List.take 1 columns ++ List.filter (.name >> isShown state) (List.drop 1 columns)
    in
    div [ class "h-full overflow-auto bg-base-100" ]
        [ table [ class "table table-sm table-pin-rows whitespace-nowrap" ]
            [ thead [ class "relative z-20" ]
                [ tr []
                    (case List.indexedMap (\index column -> Html.map config.change (heading state index column)) shown of
                        first :: others ->
                            first :: (config.action |> Maybe.map (\_ -> [ td [] [] ]) |> Maybe.withDefault []) ++ others

                        [] ->
                            []
                    )
                ]
            , tbody [] (List.map (viewRow config shown) (sortRows columns state rows))
            ]
        , menu
            |> Maybe.andThen (\open -> columns |> List.filter (.name >> (==) open.column) |> List.head |> Maybe.map (viewMenu config.window state columns open))
            |> Maybe.withDefault (text "")
            |> Html.map config.change
        ]


heading : State -> Int -> Column row click -> Html Msg
heading { sort } index column =
    let
        ( order, sign, next ) =
            if sort.column /= column.name then
                ( "none", "", { column = column.name, part = "", descending = False } )

            else if sort.descending then
                ( "descending", " ▼", { sort | descending = False } )

            else
                ( "ascending", " ▲", { sort | descending = True } )

        opening =
            Decode.map2 (\x y -> Open column.name { x = x, y = y }) (Decode.field "clientX" Decode.float) (Decode.field "clientY" Decode.float)
    in
    th
        [ scope "col"
        , attribute "aria-sort" order
        , class (alignment column)
        , classList [ ( pinned, index == 0 ) ]
        , on "mousedown" (rightButton opening)
        , preventDefaultOn "contextmenu" (Decode.map (\msg -> ( msg, True )) opening)
        ]
        [ button [ class "cursor-pointer", title column.description, onClick (SortBy next) ]
            [ text column.name
            , span [ attribute "aria-hidden" "true" ]
                [ text
                    (if sort.column == column.name && sort.part /= "" then
                        " (" ++ sort.part ++ ")" ++ sign

                     else
                        sign
                    )
                ]
            ]

        -- Not every phone opens the menu when the finger stays
        , button [ type_ "button", class "hidden pointer-coarse:inline px-2", attribute "aria-label" ("Menu of " ++ column.name), on "click" opening ] [ text "⋮" ]
        ]


rightButton : Decoder a -> Decoder a
rightButton message =
    Decode.field "button" Decode.int
        |> Decode.andThen
            (\number ->
                if number == 2 then
                    message

                else
                    Decode.fail "another button"
            )


{-| The first column stays when the table scrolls. The class of daisyUI for it pins all the titles.
-}
pinned : String
pinned =
    "sticky left-0 z-10 bg-base-100"


alignment : Column row click -> String
alignment { numeric } =
    if numeric then
        "text-right"

    else
        "text-left"


viewRow : Config row click msg -> List (Column row click) -> row -> Html msg
viewRow { click, select, action } columns row =
    let
        content column =
            List.map (Html.map click) (column.cell row)
    in
    tr [ class "hover:bg-base-300" ]
        (List.map (\column -> th [ scope "row", class pinned ] [ button [ class "link link-hover", onClick (select row) ] (content column) ]) (List.take 1 columns)
            ++ (action |> Maybe.map (\( name, act ) -> [ td [] [ button [ class "btn btn-xs", onClick (act row) ] [ text name ] ] ]) |> Maybe.withDefault [])
            ++ List.map (\column -> td [ class (alignment column) ] (content column)) (List.drop 1 columns)
        )



-- MENU


menuId : String
menuId =
    "column-menu"


itemId : Int -> String
itemId index =
    menuId ++ "-" ++ String.fromInt index


type Line
    = Item String Msg
    | Title String
    | Separator


{-| ReportColumnPopup in reportui.c of the original. The player can hold the right button, and release it on an item.
-}
viewMenu : { width : Float, height : Float } -> State -> List (Column row click) -> Menu -> Column row click -> Html Msg
viewMenu window { hidden } columns { place } { name, parts } =
    let
        sorts prefix descending =
            let
                sort part =
                    SortBy { column = name, part = part, descending = descending }
            in
            if List.isEmpty parts then
                [ Item (prefix ++ name) (sort "") ]

            else
                Title (prefix ++ name) :: List.map (\( part, _ ) -> Item part (sort part)) parts ++ [ Item "Weighted Average" (sort "") ]

        canHide =
            List.head columns |> Maybe.map (.name >> (/=) name) |> Maybe.withDefault False

        missing =
            columns |> List.drop 1 |> List.map .name |> List.filter (\one -> List.member one hidden)

        lines =
            List.concat
                [ sorts "Sort by " False
                , sorts "Reverse Sort by " True
                , if canHide then
                    [ Separator, Item ("Hide the " ++ name ++ " column") (Hide name) ]

                  else
                    []
                , if List.isEmpty missing then
                    []

                  else
                    Separator :: List.map (\one -> Item ("Show the " ++ one ++ " column") (Show one)) missing
                ]

        count =
            List.filter isItem lines |> List.length

        px value =
            String.fromFloat value ++ "px"

        across =
            if place.x > window.width / 2 then
                style "right" (px (window.width - place.x + 2))

            else
                style "left" (px (place.x + 2))
    in
    div [ class "fixed inset-0 z-40", onClick Close, on "mousedown" (rightButton (Decode.succeed Close)), preventDefaultOn "contextmenu" (Decode.succeed ( Ignored, True )) ]
        [ div
            [ id menuId
            , tabindex -1
            , attribute "role" "menu"
            , attribute "aria-label" name
            , class "absolute py-1 bg-base-300 border border-base-content/30 shadow-lg text-sm overflow-y-auto outline-none"
            , across
            , style "top" (px (place.y + 2))
            , style "max-height" (px (window.height - place.y - 8))
            , stopPropagationOn "mousedown" (Decode.succeed ( Ignored, True ))
            , preventDefaultOn "keydown" (menuKey count)
            ]
            (viewLines 0 lines)
        ]


isItem : Line -> Bool
isItem line =
    case line of
        Item _ _ ->
            True

        _ ->
            False


viewLines : Int -> List Line -> List (Html Msg)
viewLines index lines =
    case lines of
        (Item name msg) :: others ->
            button
                [ id (itemId index)
                , type_ "button"
                , attribute "role" "menuitem"
                , class "block w-full text-left px-4 py-1 pointer-coarse:py-2 cursor-pointer hover:bg-primary hover:text-primary-content focus:bg-primary focus:text-primary-content outline-none"
                , onClick msg
                , on "mouseup" (rightButton (Decode.succeed msg))
                ]
                [ text name ]
                :: viewLines (index + 1) others

        (Title name) :: others ->
            div [ class "px-2 py-1 font-bold opacity-70" ] [ text name ] :: viewLines index others

        Separator :: others ->
            hr [ class "my-1 border-base-content/30" ] [] :: viewLines index others

        [] ->
            []


{-| Before any arrow, the menu itself has the focus: the first arrow down goes to the first item.
-}
menuKey : Int -> Decoder ( Msg, Bool )
menuKey count =
    Decode.map2 Tuple.pair (Decode.field "key" Decode.string) (Decode.at [ "target", "id" ] Decode.string)
        |> Decode.andThen
            (\( key, target ) ->
                case key of
                    "ArrowDown" ->
                        if target == menuId then
                            Decode.succeed (MoveInMenu count 0)

                        else
                            Decode.succeed (MoveInMenu count 1)

                    "ArrowUp" ->
                        Decode.succeed (MoveInMenu count -1)

                    "Escape" ->
                        Decode.succeed Close

                    "Tab" ->
                        Decode.succeed Close

                    _ ->
                        Decode.fail "another key"
            )
        |> Decode.map (\msg -> ( msg, True ))



-- STORAGE


encode : State -> Encode.Value
encode { sort, before, hidden } =
    Encode.object
        [ ( "sort", encodeSort sort )
        , ( "before", before |> Maybe.map encodeSort |> Maybe.withDefault Encode.null )
        , ( "hidden", Encode.list Encode.string hidden )
        ]


encodeSort : Sort -> Encode.Value
encodeSort { column, part, descending } =
    Encode.object [ ( "column", Encode.string column ), ( "part", Encode.string part ), ( "descending", Encode.bool descending ) ]


decoder : Decoder State
decoder =
    Decode.map3 State
        (Decode.field "sort" sortDecoder)
        (Decode.field "before" (Decode.nullable sortDecoder))
        (Decode.field "hidden" (Decode.list Decode.string))


sortDecoder : Decoder Sort
sortDecoder =
    Decode.map3 Sort
        (Decode.field "column" Decode.string)
        (Decode.field "part" Decode.string)
        (Decode.field "descending" Decode.bool)
