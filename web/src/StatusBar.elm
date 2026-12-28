module StatusBar exposing (view)

{-| Under the map: what is selected, where it is, and how far from what receives the orders (DrawScannerSBar in scan.c of the
original). While the player measures a distance, it shows the other end.
-}

import Format
import Html exposing (Html, div, text)
import Html.Attributes exposing (attribute, class)
import Map.Object as Object exposing (Object)
import Turn exposing (Point, Turn, Waypoint)


type alias Shown =
    { id : String
    , place : Point
    , name : String
    , distance : String
    }


{-| `waypoint` is the selected one of the fleet that receives the orders, and its number.
-}
view : Turn -> { selected : Maybe Object, commanded : Maybe Object, waypoint : Maybe ( Int, Waypoint ), measured : Maybe { start : Point, place : Point, name : String } } -> Html msg
view turn { selected, commanded, waypoint, measured } =
    let
        from place =
            case commanded of
                Just object ->
                    if Object.position object == place then
                        ""

                    else
                        Format.lightYears (Object.position object) place ++ " from " ++ Object.name turn object

                Nothing ->
                    ""

        ofObject object =
            { id =
                case object of
                    Object.Planet planet ->
                        let
                            (Turn.PlanetId id) =
                                planet.id
                        in
                        "ID #" ++ String.fromInt (id + 1)

                    _ ->
                        ""
            , place = Object.position object
            , name = Object.name turn object
            , distance = from (Object.position object)
            }

        ofWaypoint ( number, { name, position } ) =
            { id = "WP #" ++ String.fromInt number
            , place = position
            , name =
                if name == "" then
                    "Deep Space Waypoint"

                else
                    name
            , distance = from position
            }

        -- Selecting a waypoint leaves the fleet selected
        isOfFleet =
            Maybe.map2 Object.same selected commanded |> Maybe.withDefault False

        shown =
            case ( measured, waypoint, isOfFleet ) of
                ( Just { start, place, name }, _, _ ) ->
                    Just { id = "", place = place, name = name, distance = Format.lightYears start place }

                ( Nothing, Just one, True ) ->
                    Just (ofWaypoint one)

                _ ->
                    Maybe.map ofObject selected
    in
    div [ class "flex gap-x-4 px-3 py-0.5 h-6 bg-base-300 text-sm whitespace-nowrap overflow-hidden", attribute "role" "status" ]
        (shown |> Maybe.map viewShown |> Maybe.withDefault [])


viewShown : Shown -> List (Html msg)
viewShown { id, place, name, distance } =
    [ div [ class "min-w-14 max-lg:hidden" ] [ text id ]
    , div [] [ text ("X: " ++ String.fromInt place.x) ]
    , div [] [ text ("Y: " ++ String.fromInt place.y) ]
    , div [ class "font-bold truncate" ] [ text name ]
    , div [ class "ml-auto truncate" ] [ text distance ]
    ]
