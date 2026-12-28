module LettersTest exposing (suite)

import Expect
import Letters exposing (Msg(..))
import Order exposing (Letter, Order(..))
import Test exposing (Test, describe, test)


one : Letter
one =
    { id = 1, to = Nothing, reply = Nothing, text = "Hello" }


two : Letter
two =
    { id = 2, to = Just 1, reply = Just 4, text = "Peace?" }


three : Letter
three =
    { id = 3, to = Just 1, reply = Nothing, text = "War" }


{-| The orders are done, as by the draft.
-}
run : List Letter -> Letters.State -> List Msg -> ( Letters.State, List Letter )
run letters state msgs =
    let
        step msg ( now, list ) =
            Letters.update { letters = list, longest = 12 } msg now |> Tuple.mapSecond (List.foldl do list)

        do order list =
            case order of
                SendMessage letter ->
                    (List.filter (.id >> (/=) letter.id) list
                        ++ (if letter.text == "" then
                                []

                            else
                                [ letter ]
                           )
                    )
                        |> List.sortBy .id

                _ ->
                    list
    in
    List.foldl step ( state, letters ) msgs


unread : { to : Maybe Int, reply : Maybe Int }
unread =
    { to = Nothing, reply = Nothing }


shown : List Letter -> List Msg -> ( String, List Letter )
shown letters msgs =
    run letters (Letters.open letters unread Letters.init) msgs |> Tuple.mapFirst (.letter >> .text)


suite : Test
suite =
    describe "Letters"
        [ test "a message is an order once the player leaves it" <|
            \() ->
                [ [ ChangeText "Hello" ], [ ChangeText "Hello", Keep ], [ ChangeText "Hello", Keep, Next ], [ ChangeText "Hello", Next ], [ ChangeText "Hello", Done ], [ ChangeText "  ", Done ] ]
                    |> List.map (shown [])
                    |> Expect.equal [ ( "Hello", [] ), ( "Hello", [ one ] ), ( "", [ one ] ), ( "", [ one ] ), ( "Hello", [ one ] ), ( "  ", [] ) ]
        , test "the receiver changes at once, but not without text" <|
            \() ->
                [ [ ChangeReceiver (Just 1) ], [ ChangeReceiver (Just 1), ChangeText "War", Keep ], [ ChangeText "War", ChangeReceiver (Just 1) ] ]
                    |> List.map (shown [] >> Tuple.second)
                    |> Expect.equal [ [], [ { three | id = 1 } ], [ { three | id = 1 } ] ]
        , test "goes from one to the other, and to a new one after the last" <|
            \() ->
                [ [], [ Next ], [ Next, Next ], [ Next, Next, Next ], [ Next, Next, Next, Next ], [ Next, Next, Next, Previous ], [ Next, Previous ], [ Previous ] ]
                    |> List.map (shown [ one, two, three ] >> Tuple.first)
                    |> Expect.equal [ "Hello", "Peace?", "War", "", "", "War", "Hello", "Hello" ]
        , test "a message without text is deleted, like with the button" <|
            \() ->
                [ [ Next, Delete ], [ Delete ], [ Next, ChangeText "", Next ], [ Next, ChangeText "", Previous ], [ Next, ChangeText "", Done ] ]
                    |> List.map (shown [ one, two, three ])
                    |> Expect.equal [ ( "Hello", [ one, three ] ), ( "Peace?", [ two, three ] ), ( "War", [ one, three ] ), ( "Hello", [ one, three ] ), ( "", [ one, three ] ) ]
        , test "an answer opens again, and a new one goes to the sender" <|
            \() ->
                [ { to = Just 1, reply = Just 4 }, { to = Just 1, reply = Just 5 }, unread ]
                    |> List.map (\about -> Letters.open [ one, two ] about Letters.init |> .letter)
                    |> Expect.equal [ two, { id = 3, to = Just 1, reply = Just 5, text = "" }, one ]
        , test "opens again with the last one" <|
            \() ->
                let
                    ( state, letters ) =
                        run [ one, two, three ] (Letters.open [ one, two, three ] unread Letters.init) [ Next, Done ]
                in
                ( state.isOpen, Letters.open letters unread state |> .letter ) |> Expect.equal ( False, two )
        , test "is not too long, and an end of line counts for two" <|
            \() ->
                [ "123456789012", "1234567890123", "12345\n67890", "12345\n678901", "\n\n\n\n\n\n\n\n" ]
                    |> List.map (\text -> shown [] [ ChangeText text ] |> Tuple.first)
                    |> Expect.equal [ "123456789012", "123456789012", "12345\n67890", "12345\n67890", "\n\n\n\n\n\n" ]
        , test "undo gives the older text back" <|
            \() ->
                [ Letters.saved [ one ] { one | text = "Goodbye" }, Letters.saved [] one ] |> Expect.equal [ one, { one | text = "" } ]
        ]
