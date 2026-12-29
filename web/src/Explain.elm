module Explain exposing (Factor(..), Shown, Subject(..), area, link, row, view)

{-| What the original explains while the player holds the mouse button on something (popup.c). Here a click opens it, and
another one or Escape closes it: it works with a finger and with the keyboard too.
-}

import Designer
import Dialog
import Dict
import Format exposing (number)
import Html exposing (Html, button, div, h2, p, span, table, tbody, td, text, th, thead, tr)
import Html.Attributes exposing (attribute, class, classList, id, scope, style, tabindex, type_)
import Html.Events exposing (on, preventDefaultOn)
import Json.Decode as Decode
import Orders
import Pane
import Population
import Technologies
import Turn exposing (CargoKind(..), Design, Environment, Fleet, Minerals, Planet, PlanetId, Range, Squadron, Turn)


type Subject
    = Mineral PlanetId CargoKind
    | Mines PlanetId
    | Factories PlanetId
    | Resources PlanetId
    | People PlanetId
    | Conditions PlanetId Factor
    | Technology String
    | Ship { owner : Int, id : Int }
    | Starbase { owner : Int, id : Int }
    | Ships { owner : Int, number : Int }
    | Player Int
    | Trait String String


type Factor
    = Gravity
    | Temperature
    | Radiation


{-| `place` is where the player clicked in the window, in pixels: Nothing with the keyboard.
-}
type alias Shown =
    { subject : Subject
    , place : Maybe { x : Float, y : Float }
    }


{-| Something that explains itself.
-}
link : (Shown -> msg) -> Subject -> List (Html msg) -> Html msg
link explain subject =
    area explain subject [ class "text-left cursor-pointer hover:underline decoration-dotted underline-offset-4" ]


{-| The same, with its own style.
-}
area : (Shown -> msg) -> Subject -> List (Html.Attribute msg) -> List (Html msg) -> Html msg
area explain subject attributes =
    button (type_ "button" :: on "click" (Decode.map (Shown subject >> explain) clicked) :: attributes)


clicked : Decode.Decoder (Maybe { x : Float, y : Float })
clicked =
    Decode.map3
        (\times x y ->
            if times == 0 then
                Nothing

            else
                Just { x = x, y = y }
        )
        (Decode.field "detail" Decode.int)
        (Decode.field "clientX" Decode.float)
        (Decode.field "clientY" Decode.float)


{-| For `Pane.rowsOf`: the value explains itself.
-}
row : (Shown -> msg) -> Subject -> ( String, String ) -> ( Html msg, Html msg )
row explain subject ( name, value ) =
    ( text name, link explain subject [ text value ] )


{-| Nothing to show when what it was about is gone.
-}
view : msg -> { width : Float, height : Float } -> Turn -> Shown -> Html msg
view close window turn { subject, place } =
    case content turn subject of
        Just { title, isWide, parts } ->
            div [ class "fixed inset-0 z-[60] flex items-center justify-center p-2", on "click" (unlessUnfolding close) ]
                [ div
                    ([ id "explanation"
                     , tabindex -1
                     , attribute "role" "dialog"
                     , attribute "aria-modal" "true"
                     , attribute "aria-label" title
                     , class "bg-base-100 border border-base-content/40 shadow-xl overflow-y-auto max-h-full p-3 text-sm outline-none flex flex-col gap-1"
                     , classList [ ( "w-96 max-w-[calc(100vw-1rem)]", not isWide ), ( "w-full max-w-3xl", isWide ) ]
                     , preventDefaultOn "keydown" (closing close)
                     ]
                        ++ (if isWide then
                                []

                            else
                                place |> Maybe.map (beside window) |> Maybe.withDefault []
                           )
                    )
                    ((if isWide then
                        text ""

                      else
                        h2 [ class "font-bold text-center" ] [ text title ]
                     )
                        :: parts
                    )
                ]

        Nothing ->
            text ""


closing : msg -> Decode.Decoder ( msg, Bool )
closing close =
    Decode.field "key" Decode.string
        |> Decode.andThen
            (\key ->
                if key == "Escape" then
                    Decode.succeed ( close, True )

                else if List.member key [ "Enter", " " ] then
                    unlessUnfolding ( close, True )

                else
                    Decode.fail "another key"
            )


{-| Everything closes it, but what folds and unfolds a part of it.
-}
unlessUnfolding : a -> Decode.Decoder a
unlessUnfolding result =
    Decode.at [ "target", "localName" ] Decode.string
        |> Decode.andThen
            (\name ->
                if name == "summary" then
                    Decode.fail "it stays"

                else
                    Decode.succeed result
            )


{-| Under what was clicked, or above it in the lower half of the window. It is 24rem wide.
-}
beside : { width : Float, height : Float } -> { x : Float, y : Float } -> List (Html.Attribute msg)
beside window { x, y } =
    let
        px value =
            String.fromFloat value ++ "px"

        side =
            if y > window.height / 2 then
                [ style "bottom" (px (window.height - y + 8)), style "max-height" (px (y - 16)) ]

            else
                [ style "top" (px (y + 8)), style "max-height" (px (window.height - y - 16)) ]
    in
    class "absolute" :: style "left" ("max(0.5rem, min(" ++ px x ++ ", 100vw - 24.5rem))") :: side


type alias Content msg =
    { title : String, isWide : Bool, parts : List (Html msg) }


content : Turn -> Subject -> Maybe (Content msg)
content turn subject =
    let
        ofPlanet id toContent =
            Turn.planetWith id turn |> Maybe.andThen toContent

        sentences title list =
            { title = title, isWide = False, parts = List.map (\sentence -> p [] [ text sentence ]) list }
    in
    case subject of
        Mineral id kind ->
            ofPlanet id (mineral kind >> Just)

        Mines id ->
            ofPlanet id (\planet -> industry turn planet { one = "Mine", many = "Mines", present = .mines, most = .mostMines, operated = .maxMines } |> Maybe.map (sentences "Mine Info"))

        Factories id ->
            ofPlanet id (\planet -> industry turn planet { one = "Factory", many = "Factories", present = .factories, most = .mostFactories, operated = .maxFactories } |> Maybe.map (sentences "Factory Info"))

        Resources id ->
            ofPlanet id (\planet -> planet.economy |> Maybe.map (resources planet >> sentences "Resource Info"))

        People id ->
            ofPlanet id (\planet -> Just (sentences planet.name (Population.describe turn planet)))

        Conditions id factor ->
            ofPlanet id (\planet -> planet.environment |> Maybe.map (environment turn planet factor >> sentences (factorName factor)))

        Technology name ->
            turn.technologies |> List.filter (.name >> (==) name) |> List.head |> Maybe.map (\one -> { title = name, isWide = True, parts = [ Technologies.viewTechnology turn one ] })

        Ship id ->
            designOf turn False id |> Maybe.map (sheet turn False)

        Starbase id ->
            designOf turn True id |> Maybe.map (sheet turn True)

        Ships id ->
            Turn.fleetWith id turn |> Maybe.map ships

        Trait title explanation ->
            Just (sentences title [ explanation ])

        Player id ->
            Just
                { title = Turn.playerName turn id
                , isWide = False
                , parts = [ p [ class "text-center" ] [ text ("Player #" ++ String.fromInt (id + 1)) ] ]
                }


designOf : Turn -> Bool -> { owner : Int, id : Int } -> Maybe Design
designOf turn starbase { owner, id } =
    let
        isStarbase { hull } =
            turn.technologies |> List.filter (.name >> (==) hull) |> List.head |> Maybe.andThen .hull |> Maybe.map .starbase |> Maybe.withDefault False
    in
    (if owner /= turn.player then
        List.filter (isStarbase >> (==) starbase) turn.otherDesigns

     else if starbase then
        turn.starbaseDesigns

     else
        turn.designs
    )
        |> List.filter (\design -> design.owner == owner && design.id == id)
        |> List.head


sheet : Turn -> Bool -> Design -> Content msg
sheet turn starbase design =
    { title = design.name, isWide = True, parts = [ h2 [ class "text-lg font-bold" ] [ text design.name ], Designer.viewSheet turn starbase design ] }


mineral : CargoKind -> Planet -> Content msg
mineral kind planet =
    let
        get : Minerals -> Int
        get =
            case kind of
                Ironium ->
                    .ironium

                Boranium ->
                    .boranium

                _ ->
                    .germanium

        concentration value =
            number value
                ++ (if not planet.homeworld then
                        ""

                    else if value < 30 then
                        " (30)"

                    else
                        " (HW)"
                   )
    in
    { title = Orders.cargoName kind
    , isWide = False
    , parts =
        [ Pane.rows
            (( "On Surface:", planet.surface |> Maybe.map (\surface -> number (get surface) ++ "kT") |> Maybe.withDefault "Unknown" )
                :: ( "Mineral Concentration:", planet.concentration |> Maybe.map (get >> concentration) |> Maybe.withDefault "Unknown" )
                :: (planet.mined |> Maybe.map (\mined -> [ ( "Mining Rate:", number (get mined) ++ "kT/yr" ) ]) |> Maybe.withDefault [])
            )
        ]
    }


type alias Industry =
    { one : String
    , many : String
    , present : Turn.Installations -> Int
    , most : Turn.Economy -> Int
    , operated : Turn.Economy -> Int
    }


industry : Turn -> Planet -> Industry -> Maybe (List String)
industry turn planet { one, many, present, most, operated } =
    let
        count value =
            String.fromInt value
                ++ " "
                ++ (if value == 1 then
                        one

                    else
                        many
                   )

        sentences installations economy =
            if economy.orbital then
                if one == "Mine" then
                    "Your race is incapable of building mines. However, your colonists have an innate mining ability equal to one tenth the square root of the starbase population."

                else
                    "Your race is incapable of building factories."

            else
                "You have "
                    ++ count (present installations)
                    ++ " on "
                    ++ planet.name
                    ++ ".  You may build up to "
                    ++ count (most economy)
                    ++ "; however, your colonists are currently capable of operating only "
                    ++ String.fromInt (operated economy)
                    ++ " of them."
    in
    if planet.owner == Just turn.player then
        Maybe.map2 sentences planet.installations planet.economy |> Maybe.map List.singleton

    else
        Nothing


resources : Planet -> Turn.Economy -> List String
resources { name } economy =
    let
        given =
            economy.resources - economy.available
    in
    [ name ++ " generates " ++ number economy.resources ++ " resources each year."
    , (if given > 0 then
        number given

       else
        "None"
      )
        ++ " of these resources have been allocated to research."
    ]
        ++ (if given > 0 then
                [ "That leaves " ++ number economy.available ++ " resources for use by the planet." ]

            else
                []
           )
        ++ (if economy.orbital then
                [ "Your resources at the planet are equal to the square root of its population." ]

            else
                []
           )


factorName : Factor -> String
factorName factor =
    case factor of
        Gravity ->
            "Gravity"

        Temperature ->
            "Temperature"

        Radiation ->
            "Radiation"


{-| PtDisplayPlanetStateInfo of the original. What the terraforming can do goes from the present value to the best one.
-}
environment : Turn -> Planet -> Factor -> Environment -> List String
environment { race } planet factor present =
    let
        name =
            factorName factor

        part =
            case factor of
                Gravity ->
                    { get = .gravity, range = race.gravity, format = Format.gravity }

                Temperature ->
                    { get = .temperature, range = race.temperature, format = Format.temperature }

                Radiation ->
                    { get = .radiation, range = race.radiation, format = Format.radiation }

        now =
            part.get present

        best =
            planet.terraformed |> Maybe.map (.environment >> part.get) |> Maybe.withDefault now

        improved =
            planet.terraformed |> Maybe.map (.alone >> part.get)
    in
    List.concat
        [ [ name ++ " currently is " ++ part.format now ++ "." ]
        , [ tolerance name part.format part.range ]
        , if best == now then
            []

          else
            [ "You currently possess technology to modify the "
                ++ name
                ++ " on "
                ++ planet.name
                ++ " within the range of "
                ++ part.format (min now best)
                ++ " to "
                ++ part.format (max now best)
                ++ "."
            ]
        , case ( best /= now, improved, planet.value ) of
            ( True, Just value, Just before ) ->
                if value > before then
                    [ "If you were to terraform " ++ name ++ " to " ++ part.format best ++ ", the planet's value would improve to " ++ String.fromInt value ++ "%." ]

                else
                    []

            _ ->
                []
        , part.range |> Maybe.map (distance now) |> Maybe.withDefault []
        ]


tolerance : String -> (Int -> String) -> Maybe Range -> String
tolerance name format range =
    case range of
        Just { low, high } ->
            "Your colonists prefer planets where the " ++ name ++ " is between " ++ format low ++ " and " ++ format high ++ "."

        Nothing ->
            "Your colonists are immune to the effects of " ++ name ++ "."


{-| The ideal of a race is the middle of its range.
-}
distance : Int -> Range -> List String
distance now { low, high } =
    let
        ideal =
            (low + high) // 2
    in
    if now == ideal then
        []

    else if now < low then
        [ outside (low - now) ]

    else if now > high then
        [ outside (now - high) ]

    else
        [ "This value is " ++ String.fromInt (abs (now - ideal)) ++ "% away from the ideal value for your race." ]


outside : Int -> String
outside by =
    "This value is " ++ String.fromInt by ++ "% outside the habitable range for your race."


ships : Fleet -> Content msg
ships fleet =
    let
        isDamaged =
            List.any (.damaged >> (<) 0) fleet.composition

        header attributes name =
            th (scope "col" :: attributes) [ text name ]

        line one =
            tr [ classList [ ( "text-red-400", one.damaged > 0 ) ] ]
                (td []
                    [ text
                        (if one.name == "" then
                            "Unknown"

                         else
                            one.name
                        )
                    ]
                    :: td [ class "text-right" ] [ text (number one.ships) ]
                    :: (if isDamaged then
                            [ td [ class "text-right" ] [ text (damage one) ] ]

                        else
                            []
                       )
                )
    in
    { title = fleet.name
    , isWide = False
    , parts =
        [ table [ class "w-full" ]
            [ thead []
                [ tr [ class "border-b" ]
                    (header [ class "text-left" ] "Ship Name"
                        :: header [ class "text-right" ] "#"
                        :: (if isDamaged then
                                [ header [ class "text-right" ] "Damage" ]

                            else
                                []
                           )
                    )
                ]
            , tbody [] (List.map line fleet.composition)
            ]
        ]
    }


{-| The damaged ships, and what each of them lost: never 0, as in the original.
-}
damage : Squadron -> String
damage one =
    if one.damaged == 0 then
        ""

    else
        String.fromInt (max 1 (one.damaged * one.ships // 100)) ++ "@" ++ String.fromInt (max 1 (one.damage // 5)) ++ "%"
