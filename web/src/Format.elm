module Format exposing (gravity, number, radiation, temperature)

{-| Numbers as the original game writes them.
-}


{-| With commas between the thousands.
-}
number : Int -> String
number value =
    if value < 0 then
        "-" ++ number (negate value)

    else if value < 1000 then
        String.fromInt value

    else
        number (value // 1000) ++ "," ++ String.padLeft 3 '0' (String.fromInt (modBy 1000 value))


{-| From 0 to 100, as in PszCalcGravity of the original: slow near 1g, then fast, and inverted below it.
-}
gravity : Int -> String
gravity value =
    let
        distance =
            abs (value - 50)

        above =
            if distance <= 25 then
                distance * 4 + 100

            else
                (distance - 25) * 24 + 200

        hundredths =
            if value < 50 then
                10000 // above

            else
                above
    in
    String.fromInt (hundredths // 100) ++ "." ++ String.padLeft 2 '0' (String.fromInt (modBy 100 hundredths)) ++ "g"


temperature : Int -> String
temperature value =
    String.fromInt (value * 4 - 200) ++ "°C"


radiation : Int -> String
radiation value =
    String.fromInt value ++ "mR"
