module Report exposing (State, init, view)

{-| The table of the planets of the player, as the planet report of the original. A click on the name of a column
sorts by it, another click reverses the order.
-}

import Format exposing (number)
import Html exposing (Html, button, div, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, class, classList, scope, title)
import Html.Events exposing (onClick)
import Map.Object as Object exposing (Object)
import Turn exposing (Economy, Installations, Minerals, Planet, PlanetId, Turn)


{-| `column` is the name of the column that sorts the table.
-}
type alias State =
    { column : String
    , descending : Bool
    }


init : State
init =
    { column = "Planet", descending = False }


{-| The planets of the player always have these.
-}
type alias Row =
    { planet : Planet
    , installations : Installations
    , economy : Economy
    }


type alias Column =
    { name : String
    , description : String
    , numeric : Bool
    , key : Row -> Key
    , cell : Row -> List (Html Never)
    }


type Key
    = Amount Int
    | Word String


view : (State -> msg) -> (Object -> msg) -> Turn -> State -> Html msg
view sort select turn state =
    let
        list =
            columns turn

        rows =
            turn.planets
                |> List.filter (\planet -> planet.owner == Just turn.player)
                |> List.filterMap (\planet -> Maybe.map2 (Row planet) planet.installations planet.economy)

        sorted =
            case list |> List.filter (\column -> column.name == state.column) |> List.head of
                Just column ->
                    List.sortWith (\a b -> compareKeys (column.key a) (column.key b)) rows

                Nothing ->
                    rows
    in
    div [ class "h-full overflow-auto bg-base-100" ]
        [ table [ class "table table-sm table-pin-rows whitespace-nowrap" ]
            [ thead [ class "relative z-20" ] [ tr [] (List.indexedMap (heading sort state) list) ]
            , tbody []
                (List.map (viewRow select list)
                    (if state.descending then
                        List.reverse sorted

                     else
                        sorted
                    )
                )
            ]
        ]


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


heading : (State -> msg) -> State -> Int -> Column -> Html msg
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


alignment : Column -> String
alignment { numeric } =
    if numeric then
        "text-right"

    else
        "text-left"


{-| The name selects the planet on the map.
-}
viewRow : (Object -> msg) -> List Column -> Row -> Html msg
viewRow select list row =
    tr [ class "hover:bg-base-300" ]
        (th [ scope "row", class pinned ] [ button [ class "link link-hover", onClick (select (Object.Planet row.planet)) ] [ text row.planet.name ] ]
            :: List.map (\column -> td [ class (alignment column) ] (List.map (Html.map never) (column.cell row))) (List.drop 1 list)
        )


{-| The first one is the name, that viewRow writes.
-}
columns : Turn -> List Column
columns turn =
    [ words "Planet" "Name of the planet" (.planet >> .name)
    , words "Starbase" "Design of the starbase" (.economy >> .starbaseDesign)
    , amount "Population" "Colonists" (.planet >> .population) number
    , amount "Cap" "Population, in percent of what the planet can support" (\{ planet, economy } -> Turn.capacity planet economy) percent
    , amount "Value" "For your race" (.planet >> .value >> Maybe.withDefault 0) percent
    , words "Production" "First line of the production queue" (.economy >> .queue >> List.head >> Maybe.map Format.production >> Maybe.withDefault "")
    , amount "Mines" "Number of mines" (.installations >> .mines) number
    , amount "Factories" "Number of factories" (.installations >> .factories) number
    , { name = "Defense"
      , description = "Share of the bombs that the defenses stop"
      , numeric = True
      , key = \{ economy } -> Amount (round (economy.coverage * 10000))
      , cell = \{ economy } -> [ text (Format.coverage economy.coverage) ]
      }
    , minerals "Minerals" "On the surface, in kT. Sorted by their sum" (.planet >> .surface)
    , minerals "Mining rate" "Mined until next year, in kT. Sorted by their sum" (.planet >> .mined)
    , minerals "Concentration" "Of minerals. Sorted by their sum" (.planet >> .concentration)
    , amount "Resources" "Produced this year" (.economy >> .resources) number
    , words "Packets to"
        "Destination of the mass driver, and speed"
        (.economy >> .packets >> Maybe.map (\{ planet, warp } -> planetName turn planet ++ ", warp " ++ String.fromInt warp) >> Maybe.withDefault "")
    , words "Route" "Where new fleets go" (.economy >> .route >> Maybe.map (planetName turn) >> Maybe.withDefault "")
    ]


percent : Int -> String
percent value =
    String.fromInt value ++ "%"


planetName : Turn -> PlanetId -> String
planetName turn id =
    Turn.planetWith id turn |> Maybe.map .name |> Maybe.withDefault "Unknown"


words : String -> String -> (Row -> String) -> Column
words name description get =
    { name = name, description = description, numeric = False, key = get >> Word, cell = \row -> [ text (get row) ] }


amount : String -> String -> (Row -> Int) -> (Int -> String) -> Column
amount name description get format =
    { name = name, description = description, numeric = True, key = get >> Amount, cell = \row -> [ text (format (get row)) ] }


minerals : String -> String -> (Row -> Maybe Minerals) -> Column
minerals name description get =
    let
        known =
            get >> Maybe.withDefault { ironium = 0, boranium = 0, germanium = 0 }

        part label color value =
            span [ class "inline-block min-w-12 text-right", class color, title label ] [ text (number value) ]
    in
    { name = name
    , description = description
    , numeric = True
    , key = \row -> known row |> (\{ ironium, boranium, germanium } -> Amount (ironium + boranium + germanium))
    , cell =
        \row ->
            known row
                |> (\{ ironium, boranium, germanium } ->
                        [ part "Ironium" "text-blue-400" ironium
                        , part "Boranium" "text-green-400" boranium
                        , part "Germanium" "text-yellow-300" germanium
                        ]
                   )
    }
