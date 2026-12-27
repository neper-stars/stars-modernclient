module Format exposing (age, coverage, gravity, number, production, radiation, temperature)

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


{-| Of defenses, from 0 to 1.
-}
coverage : Float -> String
coverage share =
    let
        -- Not to lose a hundredth because of the binary representation
        hundredths =
            floor (share * 10000 + 0.001)
    in
    String.fromInt (hundredths // 100) ++ "." ++ String.padLeft 2 '0' (String.fromInt (modBy 100 hundredths)) ++ "%"


production : { a | name : String, auto : Bool, count : Int } -> String
production { name, auto, count } =
    number count
        ++ " "
        ++ name
        ++ (if auto then
                " (auto)"

            else
                ""
           )


{-| Of a report, in years.
-}
age : Int -> String
age years =
    if years <= 0 then
        "current"

    else if years == 1 then
        "1 year old"

    else
        String.fromInt years ++ " years old"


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
