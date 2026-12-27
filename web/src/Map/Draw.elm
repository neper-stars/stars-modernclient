module Map.Draw exposing (draw)

{-| The image of the map. Colors and shapes follow the original game and craig-stars
(scanner/canvas/{draw,colors}.ts, see THIRD\_PARTY.md).
-}

import Canvas exposing (Renderable, Shape)
import Canvas.Settings exposing (Setting, fill, stroke)
import Canvas.Settings.Advanced exposing (alpha)
import Canvas.Settings.Line exposing (lineWidth)
import Canvas.Settings.Text as Text
import Color exposing (Color)
import Map.Object as Object exposing (Object)
import Map.Viewport as Viewport exposing (Size, Viewport)
import Set exposing (Set)
import Turn exposing (Course, Fleet, Planet, Point, Turn)


{-| With more planets than this on the image, the names cover each other, and they are slow to draw.
-}
mostNames : Int
mostNames =
    150


draw : Size -> Viewport -> Maybe Object -> Turn -> List Renderable
draw size viewport selected turn =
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

        area settings radius items =
            items
                |> List.filter (\item -> radius item > 0 && visible (toFloat (radius item) * viewport.scale) item.position)
                |> List.map (\item -> circle (toFloat (radius item) * viewport.scale) item.position)
                |> Canvas.shapes settings

        planets =
            List.filter (\planet -> visible 80 planet.position) turn.planets

        places =
            turn.planets |> List.map (\planet -> key planet.position) |> Set.fromList

        ( inOrbit, inSpace ) =
            turn.fleets
                |> List.filter (\fleet -> visible 80 fleet.position)
                |> List.partition (\fleet -> Set.member (key fleet.position) places)

        mine owner =
            owner == turn.player

        marks color shape items =
            items
                |> List.filter (\item -> visible 20 item.position)
                |> List.map (\item -> shape (project item.position))
                |> Canvas.shapes [ fill color ]
    in
    List.concat
        [ [ Canvas.shapes [ fill Color.black ] [ Canvas.rect ( 0, 0 ) size.width size.height ]
          , area [ fill (Color.rgb255 60 0 0) ] .range turn.scanners
          , area [ fill (Color.rgb255 56 56 0) ] .penetrating turn.scanners
          , area [ fill (Color.rgb255 60 60 255), alpha 0.35 ] .radius (List.filter (.owner >> mine) turn.minefields)
          , area [ fill (Color.rgb255 255 60 60), alpha 0.35 ] .radius (List.filter (.owner >> mine >> not) turn.minefields)
          ]
        , [ Canvas.shapes [ stroke (Color.rgb255 60 60 255) ] (List.filterMap (route project) turn.fleets) ]
        , drawPlanets project mine planets
        , drawOrbits project mine inOrbit
        , [ fleetShapes (Color.rgb255 90 90 255) project (List.filter (.owner >> mine) inSpace)
          , fleetShapes (Color.rgb255 255 60 60) project (List.filter (.owner >> mine >> not) inSpace)
          , marks (Color.rgb255 160 90 240) (square 4) turn.wormholes
          , marks (Color.rgb255 0 255 255) (square 4) turn.traders
          , marks (Color.rgb255 255 0 255) (square 3) turn.packets
          , marks (Color.rgb255 255 255 0) (square 2) turn.salvages
          ]
        , if List.length planets <= mostNames then
            List.map (\planet -> planetName (project planet.position) planet.name) planets

          else
            []
        , drawSelected project selected
        ]


key : Point -> ( Int, Int )
key point =
    ( point.x, point.y )


drawPlanets : (Point -> Canvas.Point) -> (Int -> Bool) -> List Planet -> List Renderable
drawPlanets project mine planets =
    let
        kind planet =
            case planet.owner of
                Just owner ->
                    if mine owner then
                        Mine

                    else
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
        , ( Theirs, Color.rgb255 255 60 60, 4 )
        ]
        ++ [ Canvas.shapes [ fill Color.yellow ] (planets |> List.filter .starbase |> List.map starbase) ]


type PlanetKind
    = Mine
    | Theirs
    | Empty
    | Unexplored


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
    , ring (Color.rgb255 255 60 60) (places False)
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
            let
                ( dx, dy ) =
                    ( toFloat (waypoint.position.x - fleet.position.x), toFloat (waypoint.position.y - fleet.position.y) )

                distance =
                    sqrt (dx * dx + dy * dy)
            in
            if distance == 0 then
                { x = 0, y = 1 }

            else
                { x = dx / distance, y = dy / distance }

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


square : Float -> Canvas.Point -> Shape
square half ( x, y ) =
    Canvas.rect ( x - half, y - half ) (2 * half) (2 * half)


route : (Point -> Canvas.Point) -> Fleet -> Maybe Shape
route project fleet =
    if List.isEmpty fleet.route then
        Nothing

    else
        Just
            (Canvas.path (project fleet.position)
                (List.map (\waypoint -> Canvas.lineTo (project waypoint.position)) fleet.route)
            )


planetName : Canvas.Point -> String -> Renderable
planetName ( x, y ) =
    Canvas.text
        [ fill (Color.rgb255 220 220 220)
        , Text.font { size = 12, family = "'Segoe UI', 'Helvetica Neue', Helvetica, Arial, sans-serif" }
        , Text.align Text.Center
        ]
        ( x, y + 20 )


drawSelected : (Point -> Canvas.Point) -> Maybe Object -> List Renderable
drawSelected project selected =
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
            , Canvas.shapes [ stroke Color.white, lineWidth 2 ] [ Canvas.circle (project (Object.position object)) 11 ]
            ]
