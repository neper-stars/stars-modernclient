module Map.Draw exposing (draw, populationRadius, valueRadius)

{-| The image of the map. Colors and shapes follow the original game and craig-stars
(scanner/canvas/{draw,colors}.ts, see THIRD\_PARTY.md).
-}

import Canvas exposing (Renderable, Shape)
import Canvas.Settings exposing (Setting, fill, stroke)
import Canvas.Settings.Advanced exposing (alpha)
import Canvas.Settings.Line exposing (LineCap(..), lineCap, lineWidth)
import Canvas.Settings.Text as Text
import Color exposing (Color)
import Dict exposing (Dict)
import Map.Object as Object exposing (Object)
import Map.Viewport as Viewport exposing (Size, Viewport)
import PlayerColor
import Set exposing (Set)
import Settings exposing (Settings, View(..))
import Turn exposing (Course, Fleet, Minerals, Planet, Point, Relation(..), Turn, Wormhole)


{-| With more names than this on an image, they cover each other, and they are slow to draw. It gives each one
about 90 pixels on each side. Numbers need half of that room.
-}
roomForLabels : Size -> Int
roomForLabels size =
    round (size.width * size.height / 8000)


{-| `commanded` receives the orders: its route is shown, with its selected waypoint.
-}
type alias Marked =
    { selected : Maybe Object
    , commanded : Maybe Object
    , waypoint : Int
    }


draw : Settings -> Size -> Viewport -> Marked -> Turn -> List Renderable
draw settings size viewport ({ selected } as marked) turn =
    let
        project =
            Viewport.toScreen viewport

        visible margin point =
            let
                ( x, y ) =
                    project point
            in
            x > -margin && y > -margin && x < size.width + margin && y < size.height + margin

        circle radius point =
            Canvas.circle (project point) radius

        area style radius items =
            items
                |> List.filter (\item -> radius item > 0 && visible (toFloat (radius item) * viewport.scale) item.position)
                |> List.map (\item -> circle (toFloat (radius item) * viewport.scale) item.position)
                |> Canvas.shapes style

        planets =
            List.filter (\planet -> visible 80 planet.position) turn.planets

        places =
            turn.planets |> List.map (\planet -> key planet.position) |> Set.fromList

        fleets =
            List.filter (\fleet -> visible 80 fleet.position) (withSelected settings selected turn.fleets)

        ( inOrbit, inSpace ) =
            fleets
                |> List.partition (\fleet -> Set.member (key fleet.position) places)

        -- All the ships of a place together
        ships =
            fleets
                |> List.map (\fleet -> { owner = fleet.owner, place = key fleet.position, count = Settings.shipsShown settings turn fleet })
                |> List.filter (\{ count } -> count > 0)
                |> List.foldl (\one -> Dict.update one.place (together one >> Just)) Dict.empty

        -- "No Player Info View" says nothing of them
        colorOf owner =
            if settings.playerColors && settings.view /= NoPlayers then
                PlayerColor.of_ turn owner |> PlayerColor.toColor

            else
                plainText

        mine owner =
            owner == turn.player

        relation =
            Turn.relation turn

        minefields color wanted =
            turn.minefields
                |> List.filter (\{ owner } -> List.member (relation owner) wanted)
                |> area [ fill color, alpha 0.35 ] .radius

        flying color wanted =
            inSpace
                |> List.filter (\{ owner } -> List.member (relation owner) wanted)
                |> fleetShapes color project

        wormholes style parts =
            turn.wormholes
                |> List.filter (\{ position } -> visible 20 position)
                |> List.concatMap (.position >> project >> parts)
                |> Canvas.shapes (lineCap RoundCap :: style)

        outlines color =
            shapes [ stroke color ]

        shapes style shape items =
            items
                |> List.filter (\item -> visible 20 item.position)
                |> List.map (\item -> shape (project item.position))
                |> Canvas.shapes style
    in
    List.concat
        [ -- Whole pixels, or the last ones keep something of the previous image
          [ Canvas.shapes [ fill Color.black ] [ Canvas.rect ( 0, 0 ) (toFloat (ceiling size.width)) (toFloat (ceiling size.height)) ]
          , area [ fill (Color.rgb255 60 0 0) ] .range turn.scanners
          , area [ fill (Color.rgb255 56 56 0) ] .penetrating turn.scanners
          , minefields (Color.rgb255 60 60 255) [ Self ]
          , minefields Color.yellow [ Friend ]
          , minefields red [ Neutral, Enemy ]
          ]
        , if settings.routes then
            [ Canvas.shapes [ stroke (Color.rgb255 60 60 255) ] (List.filterMap (route project) turn.fleets) ]

          else
            []
        , drawPlanets settings viewport.scale project turn planets
        , drawOrbits project mine inOrbit
        , [ flying (Color.rgb255 90 90 255) [ Self ]
          , flying Color.yellow [ Friend ]
          , flying red [ Neutral, Enemy ]
          , Canvas.shapes [ stroke (Color.rgb255 138 43 226) ] (List.filterMap (passage project) turn.wormholes)
          , wormholes [ stroke Color.black, fill Color.black, lineWidth 3.2 ] (\center -> eye center :: arms center)
          , wormholes [ stroke (Color.rgb255 165 70 240), lineWidth 1.4 ] arms
          , wormholes [ stroke (Color.rgb255 255 60 255), fill Color.black, lineWidth 1.6 ] (eye >> List.singleton)
          , turn.traders
                |> List.map (\{ position, course } -> triangle (project position) (Maybe.withDefault { x = 0, y = 1 } course))
                |> Canvas.shapes [ fill (Color.rgb255 0 255 255) ]
          , outlines (Color.rgb255 0 255 0) (square (outline viewport.scale)) (List.filter (.owner >> mine) turn.packets)
          , outlines red (square (outline viewport.scale)) (List.filter (.owner >> mine >> not) turn.packets)
          , outlines Color.yellow (diamond (outline viewport.scale + 1)) turn.salvages
          ]
        , if settings.ships && Dict.size ships <= 2 * roomForLabels size then
            shipCounts (Maybe.map colorOf >> Maybe.withDefault plainText)
                (\place ->
                    if Set.member place places then
                        nameOffset settings viewport.scale - 4

                    else
                        14
                )
                project
                ships

          else
            []
        , if settings.names && List.length planets <= roomForLabels size then
            List.map (\planet -> planetName (planet.owner |> Maybe.map colorOf |> Maybe.withDefault plainText) (nameOffset settings viewport.scale) (project planet.position) planet.name) planets

          else
            []
        , drawCommanded project turn marked
        , drawSelected viewport.scale project turn selected
        ]


{-| The ships of a place, and who has them when they are all of the same player.
-}
type alias Crowd =
    { count : Int, owner : Maybe Int }


together : { a | owner : Int, count : Int } -> Maybe Crowd -> Crowd
together { owner, count } before =
    case before of
        Just crowd ->
            { count = crowd.count + count
            , owner =
                if crowd.owner == Just owner then
                    crowd.owner

                else
                    Nothing
            }

        Nothing ->
            { count = count, owner = Just owner }


{-| The filters do not hide the selected fleet, as in the original.
-}
withSelected : Settings -> Maybe Object -> List Fleet -> List Fleet
withSelected settings selected fleets =
    case ( settings.view, selected ) of
        ( NoPlayers, _ ) ->
            fleets

        ( _, Just (Object.Fleet fleet) ) ->
            if List.any (\other -> other.owner == fleet.owner && other.number == fleet.number) fleets then
                fleets

            else
                fleet :: fleets

        _ ->
            fleets


key : Point -> ( Int, Int )
key point =
    ( point.x, point.y )


red : Color
red =
    Color.rgb255 255 60 60


{-| The views that say nothing of a planet draw it as in the normal view, as the original does.
-}
drawPlanets : Settings -> Float -> (Point -> Canvas.Point) -> Turn -> List Planet -> List Renderable
drawPlanets settings scale project turn planets =
    let
        relation =
            Turn.relation turn

        normal =
            drawNormal project relation

        bars known unit =
            drawBars scale project unit (List.filterMap (\planet -> known planet |> Maybe.map (Tuple.pair planet)) planets)
                ++ normal False planets
    in
    case settings.view of
        Normal ->
            normal True planets

        Surface ->
            bars .surface
                (\amount -> (settings.mineralScale // 40 + amount) // (settings.mineralScale // 20))

        Concentration ->
            bars .concentration (\amount -> amount // 5)

        Value ->
            let
                ( valued, rest ) =
                    List.partition (\planet -> planet.value /= Nothing) planets
            in
            normal True rest ++ drawValues project relation turn.race.terraformsAtOnce valued

        Population ->
            let
                ( inhabited, rest ) =
                    List.partition (\planet -> planet.value /= Nothing && planet.owner /= Nothing) planets
            in
            normal True rest ++ drawPopulations scale project relation inhabited

        NoPlayers ->
            normal False (List.map (\planet -> { planet | owner = Nothing, value = Nothing }) planets)


drawNormal : (Point -> Canvas.Point) -> (Int -> Relation) -> Bool -> List Planet -> List Renderable
drawNormal project relation starbases planets =
    let
        kind planet =
            case planet.owner of
                Just owner ->
                    case relation owner of
                        Self ->
                            Mine

                        Friend ->
                            Allied

                        _ ->
                            Theirs

                Nothing ->
                    if planet.value == Nothing then
                        Unexplored

                    else
                        Empty

        group ( wanted, color, radius ) =
            planets
                |> List.filter (\planet -> kind planet == wanted)
                |> List.map (\planet -> Canvas.circle (project planet.position) radius)
                |> Canvas.shapes [ fill color ]

        starbase planet =
            let
                ( x, y ) =
                    project planet.position
            in
            Canvas.rect ( x + 4, y - 8 ) 4 4
    in
    List.map group
        [ ( Unexplored, Color.rgb255 120 120 120, 2 )
        , ( Empty, Color.white, 2.5 )
        , ( Mine, Color.rgb255 0 230 0, 4 )
        , ( Allied, Color.yellow, 4 )
        , ( Theirs, red, 4 )
        ]
        ++ [ Canvas.shapes [ fill Color.yellow ] (planets |> List.filter (\planet -> starbases && planet.starbase) |> List.map starbase) ]


type PlanetKind
    = Mine
    | Allied
    | Theirs
    | Empty
    | Unexplored


{-| Three bars of at most 20 pixels, and their axes. Half of that when the map is small.
-}
drawBars : Float -> (Point -> Canvas.Point) -> (Int -> Int) -> List ( Planet, Minerals ) -> List Renderable
drawBars scale project unit graphs =
    let
        size =
            if scale < 1 then
                { left = 3, up = 10, axis = 11, width = 2, step = 3, ratio = 0.5 }

            else
                { left = 7, up = 12, axis = 19, width = 4, step = 6, ratio = 1 }

        corner planet =
            let
                ( x, y ) =
                    project planet.position
            in
            ( x - size.left, y - size.up )

        axes ( planet, _ ) =
            let
                ( x, y ) =
                    corner planet
            in
            [ Canvas.rect ( x - 2, y ) size.axis 1, Canvas.rect ( x - 2, y - size.axis + 1 ) 1 size.axis ]

        bar index mineral ( planet, minerals ) =
            let
                ( x, y ) =
                    corner planet

                height =
                    toFloat (clamp 0 20 (unit (mineral minerals))) * size.ratio
            in
            Canvas.rect ( x + index * size.step, y - height ) size.width height
    in
    [ Canvas.shapes [ fill (Color.rgb255 192 192 192) ] (List.concatMap axes graphs)
    , Canvas.shapes [ fill (Color.rgb255 60 60 255) ] (List.map (bar 0 .ironium) graphs)
    , Canvas.shapes [ fill (Color.rgb255 0 200 0) ] (List.map (bar 1 .boranium) graphs)
    , Canvas.shapes [ fill Color.yellow ] (List.map (bar 2 .germanium) graphs)
    ]


{-| Green when the race can live there, yellow when it can after terraforming, red otherwise, with the flag
of who already does.
-}
drawValues : (Point -> Canvas.Point) -> (Int -> Relation) -> Bool -> List Planet -> List Renderable
drawValues project relation atOnce planets =
    let
        discs ( wanted, border, color ) =
            let
                places =
                    planets
                        |> List.map (\planet -> ( project planet.position, worth atOnce planet ))
                        |> List.filter (\( _, ( kind, _ ) ) -> kind == wanted)
                        |> List.map (\( place, ( _, value ) ) -> ( place, valueRadius value ))
            in
            [ Canvas.shapes [ fill border ] (List.map (\( place, radius ) -> Canvas.circle place radius) places)
            , Canvas.shapes [ fill color ] (List.map (\( place, radius ) -> Canvas.circle place (inner radius)) places)
            ]

        inner radius =
            if radius < 5 then
                max 1 (radius - 1)

            else
                radius - 2

        flags color wanted =
            planets
                |> List.filter (\{ owner } -> owner |> Maybe.map (\id -> List.member (relation id) wanted) |> Maybe.withDefault False)
                |> List.concatMap
                    (\planet ->
                        let
                            ( x, y ) =
                                project planet.position
                        in
                        [ Canvas.rect ( x, y - 19 ) 1 21, Canvas.rect ( x, y - 19 ) 7 6 ]
                    )
                |> Canvas.shapes [ fill color ]
    in
    List.concatMap discs
        [ ( Habitable, Color.rgb255 0 128 0, Color.rgb255 0 230 0 )
        , ( Terraformable, Color.rgb255 128 128 0, Color.yellow )
        , ( Hostile, Color.rgb255 128 0 0, red )
        ]
        ++ [ flags (Color.rgb255 90 90 255) [ Self ]
           , flags Color.yellow [ Friend ]
           , flags red [ Neutral, Enemy ]
           ]


type Worth
    = Habitable
    | Terraformable
    | Hostile


{-| The value that matters: the present one if the race can live there, or else the one after terraforming.
-}
worth : Bool -> Planet -> ( Worth, Int )
worth atOnce planet =
    let
        present =
            Maybe.withDefault 0 planet.value

        terraformed =
            planet.terraformed |> Maybe.map .value |> Maybe.withDefault present
    in
    if present >= 0 && not atOnce then
        ( Habitable, present )

    else if terraformed < 0 then
        ( Hostile, terraformed )

    else if atOnce then
        ( Habitable, terraformed )

    else
        ( Terraformable, terraformed )


{-| In pixels, for a value in percent.
-}
valueRadius : Int -> Float
valueRadius value =
    if value >= 0 then
        toFloat (min 10 (value // 11 + 2))

    else
        toFloat (min 10 (negate value // 5 + 2))


drawPopulations : Float -> (Point -> Canvas.Point) -> (Int -> Relation) -> List Planet -> List Renderable
drawPopulations scale project relation planets =
    let
        discs color border wanted =
            planets
                |> List.filter (\{ owner } -> owner |> Maybe.map (\id -> List.member (relation id) wanted) |> Maybe.withDefault False)
                |> List.map (\planet -> Canvas.circle (project planet.position) (populationRadius scale planet.population))
                |> Canvas.shapes [ fill color, stroke border ]
    in
    [ discs (Color.rgb255 0 230 0) (Color.rgb255 0 128 0) [ Self ]
    , discs Color.yellow (Color.rgb255 128 128 0) [ Friend ]
    , discs red red [ Neutral, Enemy ]
    ]


{-| In pixels, for a number of people. The steps are those of the original, that counts by hundreds.
-}
populationRadius : Float -> Int -> Float
populationRadius scale people =
    let
        steps =
            [ 25, 50, 100, 200, 400, 800, 1000, 1500, 2250, 3000, 4000, 5000, 6000, 7500, 9000, 11000, 14000, 18000, 25000 ]
                |> List.filter (\step -> step <= people // 100)
                |> List.length
    in
    if scale < 2 then
        toFloat ((steps + 3) // 2)

    else
        toFloat (steps + 2)


{-| On the right of each place.

`beside` is how far they are: out of the ring of the selected object, whose radius is 12 with its line, and nearer to the
fleets in deep space, or the count could be the one of a planet beside them.

-}
shipCounts : (Maybe Int -> Color) -> (( Int, Int ) -> Float) -> (Point -> Canvas.Point) -> Dict ( Int, Int ) Crowd -> List Renderable
shipCounts colorOf beside project places =
    Dict.toList places
        |> List.map
            (\( ( x, y ), { count, owner } ) ->
                let
                    ( screenX, screenY ) =
                        project { x = x, y = y }
                in
                label (colorOf owner) Text.Start ( screenX + beside ( x, y ), screenY + 4 ) (String.fromInt count)
            )


{-| Rings around the planets with fleets: white for those of the player, red for others, purple for both.
-}
drawOrbits : (Point -> Canvas.Point) -> (Int -> Bool) -> List Fleet -> List Renderable
drawOrbits project mine fleets =
    let
        places wanted =
            fleets
                |> List.filter (\fleet -> mine fleet.owner == wanted)
                |> List.map (.position >> key)
                |> Set.fromList

        ring color set =
            Set.toList set
                |> List.map (\( x, y ) -> Canvas.circle (project { x = x, y = y }) 7)
                |> Canvas.shapes [ stroke color ]

        both : Set ( Int, Int )
        both =
            Set.intersect (places True) (places False)
    in
    [ ring Color.white (places True)
    , ring red (places False)
    , ring (Color.rgb255 255 0 255) both
    ]


fleetShapes : Color -> (Point -> Canvas.Point) -> List Fleet -> Renderable
fleetShapes color project fleets =
    fleets
        |> List.map (\fleet -> triangle (project fleet.position) (heading fleet))
        |> Canvas.shapes [ fill color ]


{-| Where the fleet goes. Towards the top when it does not move.
-}
heading : Fleet -> Course
heading fleet =
    case ( fleet.route, Maybe.andThen .course fleet.seen ) of
        ( waypoint :: _, _ ) ->
            Turn.courseTo waypoint.position fleet.position |> Maybe.withDefault { x = 0, y = 1 }

        ( [], Just course ) ->
            course

        ( [], Nothing ) ->
            { x = 0, y = 1 }


triangle : Canvas.Point -> Course -> Shape
triangle ( x, y ) course =
    let
        -- forward and sideways of the fleet, with y towards the bottom as on the screen
        place forward side =
            ( x + course.x * forward - course.y * side
            , y - course.y * forward - course.x * side
            )
    in
    Canvas.path (place 6 0) [ Canvas.lineTo (place -4 4), Canvas.lineTo (place -4 -4) ]


{-| A wormhole is a whirl: a dark eye with a ring around it, and short arms that curl around the ring.
-}
eye : Canvas.Point -> Shape
eye center =
    Canvas.circle center 2.6


arms : Canvas.Point -> List Shape
arms ( x, y ) =
    let
        steps =
            8

        place start step =
            let
                part =
                    toFloat step / steps

                radius =
                    2.6 + 3.9 * part

                angle =
                    degrees (start + 80 * part)
            in
            ( x + radius * cos angle, y + radius * sin angle )
    in
    List.map (\start -> Canvas.path (place start 0) (List.range 1 steps |> List.map (place start >> Canvas.lineTo))) [ 0, 60, 120, 180, 240, 300 ]


{-| The line between the two ends of a wormhole, when the player knows them.
-}
passage : (Point -> Canvas.Point) -> Wormhole -> Maybe Shape
passage project { position, destination } =
    Maybe.map (\end -> Canvas.path (project position) [ Canvas.lineTo (project end) ]) destination


square : Float -> Canvas.Point -> Shape
square half ( x, y ) =
    Canvas.rect ( x - half, y - half ) (2 * half) (2 * half)


diamond : Float -> Canvas.Point -> Shape
diamond half ( x, y ) =
    Canvas.path ( x, y - half ) (List.map Canvas.lineTo [ ( x + half, y ), ( x, y + half ), ( x - half, y ), ( x, y - half ) ])


{-| Half the side of a packet, in pixels.
-}
outline : Float -> Float
outline scale =
    if scale <= 1 then
        2

    else if scale <= 1.5 then
        3

    else
        5


{-| Five years of movement on each side, as in the original: the past has lines across, the future has arrows.
-}
trajectory : Float -> Canvas.Point -> { warp : Int, course : Course } -> List Shape
trajectory scale ( x, y ) { warp, course } =
    let
        year =
            toFloat (warp * warp) * scale

        place years forward side =
            let
                along =
                    years * year + forward
            in
            ( x + course.x * along - course.y * side, y - course.y * along - course.x * side )

        past years =
            Canvas.path (place years 0 -5) [ Canvas.lineTo (place years 0 5) ]

        future years =
            Canvas.path (place years -4 -4) [ Canvas.lineTo (place years 0 0), Canvas.lineTo (place years -4 4) ]
    in
    Canvas.path (place -5 0 0) [ Canvas.lineTo (place 5 0 0) ]
        :: List.map past [ -5, -4, -3, -2, -1 ]
        ++ List.map future [ 1, 2, 3, 4, 5 ]


route : (Point -> Canvas.Point) -> Fleet -> Maybe Shape
route project fleet =
    if List.isEmpty fleet.route then
        Nothing

    else
        Just
            (Canvas.path (project fleet.position)
                (List.map (\waypoint -> Canvas.lineTo (project waypoint.position)) fleet.route)
            )


{-| Lower when the planet can be a large disc.
-}
nameOffset : Settings -> Float -> Float
nameOffset settings scale =
    if settings.view == Population && scale >= 2 then
        31

    else
        20


planetName : Color -> Float -> Canvas.Point -> String -> Renderable
planetName color below ( x, y ) =
    label color Text.Center ( x, y + below )


plainText : Color
plainText =
    Color.rgb255 220 220 220


label : Color -> Text.TextAlign -> Canvas.Point -> String -> Renderable
label color align =
    Canvas.text
        [ fill color
        , Text.font { size = 12, family = "'Segoe UI', 'Helvetica Neue', Helvetica, Arial, sans-serif" }
        , Text.align align
        ]


{-| A planet has a line to where its packets go, and another one to where its new fleets go.
-}
drawCommanded : (Point -> Canvas.Point) -> Turn -> Marked -> List Renderable
drawCommanded project turn { commanded, waypoint } =
    case commanded of
        Just (Object.Fleet fleet) ->
            [ Canvas.shapes [ stroke (Color.rgb255 0 255 255), lineWidth 1.5 ] (List.filterMap (route project) [ fleet ])
            , fleet.route
                |> List.map (\{ position } -> diamond 3 (project position))
                |> Canvas.shapes [ fill (Color.rgb255 0 255 255) ]
            , (if waypoint < 1 then
                []

               else
                List.drop (waypoint - 1) fleet.route |> List.take 1
              )
                |> List.map (\{ position } -> diamond 7 (project position))
                |> Canvas.shapes [ stroke Color.white, lineWidth 1.5 ]
            ]

        Just (Object.Planet planet) ->
            let
                line color destination =
                    destination
                        |> Maybe.andThen (\id -> Turn.planetWith id turn)
                        |> Maybe.map (\{ position } -> Canvas.shapes [ stroke color, lineWidth 1.5 ] [ Canvas.path (project planet.position) [ Canvas.lineTo (project position) ] ])
            in
            List.filterMap identity
                [ planet.economy |> Maybe.andThen .packets |> Maybe.map .planet |> line (Color.rgb255 200 80 255)
                , planet.economy |> Maybe.andThen .route |> line (Color.rgb255 0 200 0)
                ]

        _ ->
            []


drawSelected : Float -> (Point -> Canvas.Point) -> Turn -> Maybe Object -> List Renderable
drawSelected scale project turn selected =
    case selected of
        Nothing ->
            []

        Just object ->
            let
                path : List Setting
                path =
                    [ stroke (Color.rgb255 0 255 255), lineWidth 1.5 ]

                line from to =
                    Canvas.path (project from) [ Canvas.lineTo (project to) ]
            in
            [ case object of
                Object.Fleet fleet ->
                    Canvas.shapes path (List.filterMap (route project) [ fleet ])

                Object.Wormhole { position, destination } ->
                    Canvas.shapes path (destination |> Maybe.map (line position) |> Maybe.map List.singleton |> Maybe.withDefault [])

                _ ->
                    Canvas.shapes [] []
            , Object.motion turn object
                |> Maybe.map (trajectory scale (project (Object.position object)))
                |> Maybe.withDefault []
                |> Canvas.shapes path
            , Canvas.shapes [ stroke Color.white, lineWidth 2 ] [ Canvas.circle (project (Object.position object)) 11 ]
            ]
