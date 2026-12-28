module Picture exposing (Picture, design, fleet, hull, hullName, slot, slotName, technology, technologyName, view)

{-| The pictures of the ships, of the technologies and of the empty slots. Everything that shows one works without it: they
are drawn little by little (artwork/README.md).
-}

import Artwork
import Dict
import Html exposing (Html, img)
import Html.Attributes exposing (alt, class, src)
import Turn exposing (Design, Fleet, Technology, Turn)


{-| One that we have.
-}
type Picture
    = Picture String


find : String -> Maybe Picture
find name =
    Dict.get name Artwork.files |> Maybe.map Picture


{-| It says nothing to those who cannot see it: a text must be there too.
-}
view : String -> Picture -> Html msg
view classes (Picture file) =
    img [ src ("pictures/" ++ file), alt "", class "object-contain", class classes ] []


technology : Technology -> Maybe Picture
technology =
    technologyName >> find


{-| Of its file, in artwork/list.csv.
-}
technologyName : { technology | name : String, category : String } -> String
technologyName { name, category } =
    case category of
        "Ship Hulls" ->
            hullName False name 0

        "Starbase Hulls" ->
            hullName True name 0

        _ ->
            "technologies/" ++ slug category ++ "/" ++ slug name


{-| Each hull has several, from 0.
-}
hull : String -> Int -> Maybe Picture
hull name number =
    case find (hullName False name number) of
        Nothing ->
            find (hullName True name number)

        found ->
            found


hullName : Bool -> String -> Int -> String
hullName starbase name number =
    (if starbase then
        "starbases/"

     else
        "ships/"
    )
        ++ slug name
        ++ "-"
        ++ String.fromInt (number + 1)


design : Design -> Maybe Picture
design one =
    hull one.hull one.picture


{-| The one of the design that gives its name to the fleet.
-}
fleet : Turn -> Fleet -> Maybe Picture
fleet turn { owner, primary } =
    (if owner == turn.player then
        turn.designs

     else
        turn.otherDesigns
    )
        |> List.filter (\one -> one.owner == owner && one.id == primary)
        |> List.head
        |> Maybe.andThen design


slot : List String -> Maybe Picture
slot kinds =
    find ("slots/" ++ (slotName kinds |> Maybe.withDefault "any"))


{-| From the kinds of parts that a slot accepts (rgmapBuildBmps in globalsui.c of the original). The original uses the one
of "any" for the others.
-}
slotName : List String -> Maybe String
slotName kinds =
    Dict.get (List.sort kinds) slotNames


slotNames : Dict.Dict (List String) String
slotNames =
    [ ( [ "engine", "scanner", "shield", "armor", "beam", "torpedo", "bomb", "mining", "mineLayer", "electrical", "mechanical" ], "any" )
    , ( [ "engine" ], "engine" )
    , ( [ "scanner" ], "scanner" )
    , ( [ "shield" ], "shield" )
    , ( [ "beam", "torpedo" ], "weapon" )
    , ( [ "scanner", "shield", "armor", "beam", "torpedo", "mineLayer", "electrical", "mechanical" ], "general-purpose" )
    , ( [ "electrical", "mechanical" ], "electrical-mechanical" )
    , ( [ "scanner", "electrical", "mechanical" ], "scanner-electrical-mechanical" )
    , ( [ "bomb" ], "bomb" )
    , ( [ "shield", "armor" ], "shield-armor" )
    , ( [ "armor" ], "armor" )
    , ( [ "mining" ], "mining-robot" )
    , ( [ "scanner", "armor", "electrical", "mechanical" ], "armor-scanner-electrical-mechanical" )
    , ( [ "shield", "beam", "torpedo" ], "weapon-shield" )
    , ( [ "mineLayer" ], "mine-layer" )
    , ( [ "orbital" ], "orbital" )
    , ( [ "orbital", "electrical" ], "orbital-electrical" )
    , ( [ "mineLayer", "electrical", "mechanical" ], "mine-layer-electrical-mechanical" )
    , ( [ "electrical" ], "electrical" )
    , ( [ "mechanical" ], "mechanical" )
    , ( [ "shield", "electrical", "mechanical" ], "shield-electrical-mechanical" )
    ]
        |> List.map (Tuple.mapFirst List.sort)
        |> Dict.fromList


{-| Like tools/artwork.py: "Settler's Delight" becomes "settlers-delight".
-}
slug : String -> String
slug name =
    name
        |> String.toLower
        |> String.filter ((/=) '\'')
        |> String.map
            (\char ->
                if Char.isLower char || Char.isDigit char then
                    char

                else
                    ' '
            )
        |> String.words
        |> String.join "-"
