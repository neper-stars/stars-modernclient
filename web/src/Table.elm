module Table exposing (Column, Key(..), State, amount, sortRows, sortedBy, view, viewWith, words)

{-| A table that sorts: a click on the name of a column sorts by it, another click reverses the order. The first
column is a link, and stays when the table scrolls.
-}

import Html exposing (Html, button, div, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, class, classList, scope, title)
import Html.Events exposing (onClick)


{-| `column` is the name of the column that sorts the table.
-}
type alias State =
    { column : String
    , descending : Bool
    }


sortedBy : String -> State
sortedBy column =
    { column = column, descending = False }


type alias Column row =
    { name : String
    , description : String
    , numeric : Bool
    , key : row -> Key
    , cell : row -> List (Html Never)
    }


type Key
    = Amount Int
    | Word String


words : String -> String -> (row -> String) -> Column row
words name description get =
    { name = name, description = description, numeric = False, key = get >> Word, cell = \row -> [ text (get row) ] }


amount : String -> String -> (row -> Int) -> (Int -> String) -> Column row
amount name description get format =
    { name = name, description = description, numeric = True, key = get >> Amount, cell = \row -> [ text (format (get row)) ] }


view : (State -> msg) -> (row -> msg) -> List (Column row) -> List row -> State -> Html msg
view sort select =
    viewWith sort { select = select, action = Nothing }


{-| With a button for each row, that has the name of the action.
-}
viewWith : (State -> msg) -> { select : row -> msg, action : Maybe ( String, row -> msg ) } -> List (Column row) -> List row -> State -> Html msg
viewWith sort { select, action } columns rows state =
    div [ class "h-full overflow-auto bg-base-100" ]
        [ table [ class "table table-sm table-pin-rows whitespace-nowrap" ]
            [ thead [ class "relative z-20" ]
                [ tr []
                    (case List.indexedMap (heading sort state) columns of
                        first :: others ->
                            first :: (action |> Maybe.map (\_ -> [ td [] [] ]) |> Maybe.withDefault []) ++ others

                        [] ->
                            []
                    )
                ]
            , tbody []
                (List.map (viewRow select action columns) (sortRows columns state rows))
            ]
        ]


sortRows : List (Column row) -> State -> List row -> List row
sortRows columns state rows =
    let
        sorted =
            case columns |> List.filter (\column -> column.name == state.column) |> List.head of
                Just column ->
                    List.sortWith (\a b -> compareKeys (column.key a) (column.key b)) rows

                Nothing ->
                    rows
    in
    if state.descending then
        List.reverse sorted

    else
        sorted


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


heading : (State -> msg) -> State -> Int -> Column row -> Html msg
heading sort state index column =
    let
        ( order, sign, next ) =
            if state.column /= column.name then
                ( "none", "", False )

            else if state.descending then
                ( "descending", " ▼", False )

            else
                ( "ascending", " ▲", True )
    in
    th
        [ scope "col"
        , attribute "aria-sort" order
        , class (alignment column)
        , classList [ ( pinned, index == 0 ) ]
        ]
        [ button [ class "cursor-pointer", title column.description, onClick (sort { column = column.name, descending = next }) ]
            [ text column.name, span [ attribute "aria-hidden" "true" ] [ text sign ] ]
        ]


{-| The first column stays when the table scrolls. The class of daisyUI for it pins all the titles.
-}
pinned : String
pinned =
    "sticky left-0 z-10 bg-base-100"


alignment : Column row -> String
alignment { numeric } =
    if numeric then
        "text-right"

    else
        "text-left"


viewRow : (row -> msg) -> Maybe ( String, row -> msg ) -> List (Column row) -> row -> Html msg
viewRow select action columns row =
    let
        content column =
            List.map (Html.map never) (column.cell row)
    in
    tr [ class "hover:bg-base-300" ]
        (List.map (\column -> th [ scope "row", class pinned ] [ button [ class "link link-hover", onClick (select row) ] (content column) ]) (List.take 1 columns)
            ++ (action |> Maybe.map (\( name, act ) -> [ td [] [ button [ class "btn btn-xs", onClick (act row) ] [ text name ] ] ]) |> Maybe.withDefault [])
            ++ List.map (\column -> td [ class (alignment column) ] (content column)) (List.drop 1 columns)
        )
