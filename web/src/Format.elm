module Format exposing (age, coverage, distance, exactDistance, field, gravity, leftovers, lightYears, moves, number, production, radiation, schedule, space, temperature, value, waypoint)

{-| Numbers as the original game writes them.
-}


{-| With commas between the thousands.
-}
number : Int -> String
number amount =
    if amount < 0 then
        "-" ++ number (negate amount)

    else if amount < 1000 then
        String.fromInt amount

    else
        number (amount // 1000) ++ "," ++ String.padLeft 3 '0' (String.fromInt (modBy 1000 amount))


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


{-| Of research, or what can come after it.
-}
field : String -> String
field name =
    case name of
        "same" ->
            "<Same field>"

        "lowest" ->
            "<Lowest field>"

        _ ->
            String.toUpper (String.left 1 name) ++ String.dropLeft 1 name


production : { a | name : String, auto : Bool, count : Int } -> String
production { name, auto, count } =
    number count
        ++ " "
        ++ name
        ++ (if auto then
                " (Auto)"

            else
                ""
           )


{-| When what is in a queue will be built, as PszProductionETA of the original: 100 is too far to know, -1 is for the
alchemy made when another item needs minerals, and 0 for what the planet does not need.
-}
schedule : { a | auto : Bool, first : Int, last : Int } -> String
schedule { auto, first, last } =
    if first == 100 then
        if auto then
            "Unknown"

        else
            "Never"

    else if last == 100 then
        String.fromInt first ++ " - ??? years"

    else if first /= last then
        String.fromInt first ++ " - " ++ String.fromInt last ++ " years"

    else if first == 0 then
        "Skipped"

    else if first == -1 then
        "As Needed"

    else if first == 1 then
        "1 year"

    else
        String.fromInt first ++ " years"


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


{-| Between two places, as PszGetDistance of the original.
-}
distance : { x : Int, y : Int } -> { x : Int, y : Int } -> String
distance a b =
    exactDistance a b ++ " l.y."


{-| The same, where there is room.
-}
lightYears : { x : Int, y : Int } -> { x : Int, y : Int } -> String
lightYears a b =
    exactDistance a b ++ " light years"


exactDistance : { x : Int, y : Int } -> { x : Int, y : Int } -> String
exactDistance a b =
    let
        hundredths =
            round (100 * sqrt (toFloat ((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)))
    in
    String.fromInt (hundredths // 100) ++ "." ++ String.padLeft 2 '0' (String.fromInt (modBy 100 hundredths))


{-| From 0 to 100, as in PszCalcGravity of the original: slow near 1g, then fast, and inverted below it.
-}
gravity : Int -> String
gravity level =
    let
        away =
            abs (level - 50)

        above =
            if away <= 25 then
                away * 4 + 100

            else
                (away - 25) * 24 + 200

        hundredths =
            if level < 50 then
                10000 // above

            else
                above
    in
    String.fromInt (hundredths // 100) ++ "." ++ String.padLeft 2 '0' (String.fromInt (modBy 100 hundredths)) ++ "g"


temperature : Int -> String
temperature level =
    String.fromInt (level * 4 - 200) ++ "°C"


radiation : Int -> String
radiation level =
    String.fromInt level ++ "mR"


{-| Of a planet, with the value after terraforming between parentheses when it is better.
-}
value : Int -> Maybe { a | value : Int } -> String
value present terraformed =
    String.fromInt present
        ++ "%"
        ++ (case terraformed of
                Just best ->
                    if best.value > present then
                        " (" ++ String.fromInt best.value ++ "%)"

                    else
                        ""

                Nothing ->
                    ""
           )


space : { x : Int, y : Int } -> String
space { x, y } =
    "Space (" ++ String.fromInt x ++ ", " ++ String.fromInt y ++ ")"


waypoint : { a | name : String, position : { x : Int, y : Int } } -> String
waypoint { name, position } =
    if name == "" then
        space position

    else
        name


{-| Of a template of production, when research only gets what the queue leaves.
-}
leftovers : Bool -> String
leftovers only =
    if only then
        "Don't contribute to research"

    else
        "Contribute to research"


{-| How far a ship goes in a round of battle, in quarters of a square. A starbase does not move.
-}
moves : Int -> String
moves quarters =
    let
        whole =
            if quarters < 4 then
                ""

            else
                String.fromInt (quarters // 4)
    in
    if quarters == 0 then
        "--"

    else
        whole
            ++ (case modBy 4 quarters of
                    1 ->
                        "¼"

                    2 ->
                        "½"

                    3 ->
                        "¾"

                    _ ->
                        ""
               )
