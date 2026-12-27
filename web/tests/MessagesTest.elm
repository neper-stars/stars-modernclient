module MessagesTest exposing (suite)

import Example
import Expect
import Json.Decode as Decode
import Map.Object as Object
import Messages exposing (Move(..))
import Test exposing (Test, describe, test)
import Turn exposing (Goto(..), Message, PlanetId(..))


{-| The second and the last ones are filtered.
-}
messages : List Message
messages =
    [ message False, message True, message False, message False, message True ]


message : Bool -> Message
message filtered =
    { text = "", from = Nothing, to = Nothing, goto = Nothing, filtered = filtered }


places : List Message -> List (Messages.State -> Messages.State) -> List (Maybe Int)
places list steps =
    steps
        |> List.foldl (\step ( state, seen ) -> ( step state, (step state).shown :: seen )) ( Messages.init list, [] )
        |> Tuple.second
        |> List.reverse


suite : Test
suite =
    describe "Messages"
        [ test "goes over the filtered messages, and stops at the ends" <|
            \() ->
                places messages [ move Next, move Next, move Next, move Previous, move First, move Previous, move Last ]
                    |> Expect.equal [ Just 2, Just 3, Just 3, Just 2, Just 0, Just 0, Just 3 ]
        , test "shows the filtered messages on demand" <|
            \() ->
                places messages [ Messages.showAll messages True, move Next, Messages.showAll messages False, Messages.showAll messages True, move Last ]
                    |> Expect.equal [ Just 0, Just 1, Just 0, Just 0, Just 4 ]
        , test "with only filtered messages, there is one to show after the glass" <|
            \() ->
                let
                    hidden =
                        [ message True, message True ]
                in
                places hidden [ identity, Messages.showAll hidden True, Messages.showAll hidden False ]
                    |> Expect.equal [ Nothing, Just 0, Nothing ]
        , test "finds what a message is about" <|
            \() ->
                Decode.decodeString Turn.decoder Example.turn
                    |> Result.map
                        (\turn ->
                            [ GotoPlanet (PlanetId 12), GotoFleet 0 2, GotoFleet 0 500, GotoPlace { x = 1201, y = 1307 }, GotoPlace { x = 1, y = 1 } ]
                                |> List.map (\goto -> { text = "", from = Nothing, to = Nothing, goto = Just goto, filtered = False } |> Messages.target turn |> Maybe.map (Object.name turn))
                        )
                    |> Expect.equal (Ok [ Just "Sparta", Just "Little Hen #3", Nothing, Just "Sparta", Nothing ])
        ]


move : Move -> Messages.State -> Messages.State
move =
    Messages.move messages
