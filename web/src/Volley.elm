module Volley exposing (Aim, Bang(..), Frame, Line, Spot, cell, flight, frame, pause)

{-| How an attack looks on the battle board of the original (AnimateAttack in vcr.c), from animation/original.ts of
craig-stars (see THIRD\_PARTY.md).

A beam is two lines from the square of the token that fires to the middle of the one of the target. A torpedo flies there.
At the end every target gets a bang, a big one where a ship was destroyed.

-}

import Turn exposing (Shot, Square, Weapon(..))


{-| The side of a square of the board, for the places of this module.
-}
cell : Float
cell =
    64


type alias Spot =
    { x : Float, y : Float }


type alias Aim =
    { from : Square, to : Square, shot : Shot }


type alias Line =
    { from : Spot, to : Spot, strong : Bool }


type Bang
    = Small
    | Medium
    | Big


{-| `torpedo` is the one that flies, with the number of the image: it blinks.
-}
type alias Frame =
    { lines : List Line
    , bangs : List ( Bang, Spot )
    , torpedo : Maybe ( Int, Spot )
    }


{-| Between two phases, in ms. The speeds go from 1 to 5.
-}
pause : Int -> Float
pause speed =
    toFloat (690 - 120 * speed)


{-| How long the torpedoes of an attack fly, in ms. They do not at the highest speed.
-}
flight : Int -> List Aim -> Float
flight speed aims =
    aims |> List.map (flightOf speed) |> List.sum


flightOf : Int -> Aim -> Float
flightOf speed aim =
    if aim.shot.weapon == Torpedo && speed < 5 then
        toFloat (images aim) * imageTime speed

    else
        0


imageTime : Int -> Float
imageTime speed =
    toFloat (45 - 10 * speed)


{-| Eight for each square of the way.
-}
images : Aim -> Int
images { from, to } =
    8 * max (abs (from.x - to.x)) (abs (from.y - to.y))


{-| What there is to see some time after the attack began. The targets come one after the other.
-}
frame : Int -> Float -> List Aim -> Frame
frame speed time aims =
    frameOf speed time aims { lines = [], bangs = [], torpedo = Nothing }
        |> (\seen ->
                if seen.torpedo == Nothing then
                    { seen | bangs = seen.bangs ++ List.map last aims }

                else
                    seen
           )


frameOf : Int -> Float -> List Aim -> Frame -> Frame
frameOf speed time aims seen =
    case aims of
        aim :: others ->
            let
                way =
                    flightOf speed aim

                { beams, torpedo } =
                    muzzles aim

                target =
                    middle aim.to
            in
            if aim.from == aim.to then
                frameOf speed time others seen

            else if aim.shot.weapon /= Torpedo then
                frameOf speed
                    time
                    others
                    { seen
                        | lines = seen.lines ++ List.map (\from -> { from = from, to = target, strong = aim.shot.weapon == StrongBeam }) beams
                        , bangs = seen.bangs ++ [ ( Small, target ) ]
                    }

            else if time < way then
                let
                    image =
                        floor (time / imageTime speed)

                    -- The first two images are at the start, and the last one just before the target
                    done =
                        toFloat (max 0 (image - 1)) / toFloat (images aim)
                in
                { seen | torpedo = Just ( image, { x = torpedo.x + (target.x - torpedo.x) * done, y = torpedo.y + (target.y - torpedo.y) * done } ) }

            else
                frameOf speed
                    (time - way)
                    others
                    (if aim.shot.hit then
                        { seen | bangs = seen.bangs ++ [ ( Medium, target ) ] }

                     else
                        seen
                    )

        [] ->
            seen


last : Aim -> ( Bang, Spot )
last { to, shot } =
    ( if shot.kills then
        Big

      else
        Small
    , middle to
    )


middle : Square -> Spot
middle { x, y } =
    { x = (toFloat x + 0.5) * cell, y = (toFloat y + 0.5) * cell }


{-| Where the shots begin: at a third of the square around its middle, on the sides that see the target.
-}
muzzles : Aim -> { beams : List Spot, torpedo : Spot }
muzzles { from, to } =
    let
        center =
            middle from

        ( dx, dy ) =
            ( from.x - to.x, from.y - to.y )

        third =
            cell / 3

        top =
            { center | y = center.y - third }

        bottom =
            { center | y = center.y + third }

        left =
            { center | x = center.x - third }

        right =
            { center | x = center.x + third }

        vertical =
            if dy > 0 then
                top

            else
                bottom

        side =
            if dx > 0 then
                left

            else
                right
    in
    if dx == 0 || (abs dx == 1 && abs dy > 2) then
        { beams = [ right, left ], torpedo = vertical }

    else if dy == 0 || (abs dy == 1 && abs dx > 2) then
        { beams = [ top, bottom ], torpedo = side }

    else
        { beams = [ vertical, side ], torpedo = { x = side.x, y = vertical.y } }
