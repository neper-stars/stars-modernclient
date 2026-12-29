module MessagesTest exposing (suite)

import Dict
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
    [ message 1 False, message 2 True, message 1 False, message 3 False, message 2 True ]


message : Int -> Bool -> Message
message topic filtered =
    { text = "", from = Nothing, to = Nothing, goto = Nothing, topic = topic, filtered = filtered }


places : List Message -> List (Messages.State -> Messages.State) -> List (Maybe Int)
places list steps =
    steps
        |> List.foldl (\step ( state, seen ) -> ( step state, (step state).shown :: seen )) ( Messages.init Dict.empty list, [] )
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
                    |> Expect.equal [ Just 0, Just 1, Just 2, Just 2, Just 4 ]
        , test "with only filtered messages, there is one to show after the glass" <|
            \() ->
                let
                    hidden =
                        [ message 1 True, message 1 True ]
                in
                places hidden [ identity, Messages.showAll hidden True, Messages.showAll hidden False ]
                    |> Expect.equal [ Nothing, Just 0, Nothing ]
        , test "the filter of a topic hides the others of the same topic, but not the one on the screen" <|
            \() ->
                places messages [ Messages.filter (message 1 False) True, move Next, move First, Messages.filter (message 2 True) False, move First ]
                    |> Expect.equal [ Just 0, Just 3, Just 3, Just 3, Just 1 ]
        , test "finds what a message is about" <|
            \() ->
                Decode.decodeString Turn.decoder Example.turn
                    |> Result.map
                        (\turn ->
                            [ GotoPlanet (PlanetId 12), GotoProduction (PlanetId 12), GotoFleet 0 2, GotoFleet 0 500, GotoPlace { x = 1201, y = 1307 }, GotoPlace { x = 1, y = 1 }, GotoBattle 0 { x = 1123, y = 1064 }, GotoBattle 0 { x = 1150, y = 1176 }, GotoBattle 0 { x = 1, y = 1 }, GotoBattles, GotoScores, GotoResearch, GotoDesigns, GotoRelations, GotoTechnology "Laser" ]
                                |> List.map (\goto -> { text = "", from = Nothing, to = Nothing, goto = Just goto, topic = 1, filtered = False } |> Messages.target turn (Messages.init Dict.empty []) |> Maybe.map (describeTarget turn))
                        )
                    |> Expect.equal (Ok [ Just "Sparta", Just "Sparta", Just "Little Hen #3", Nothing, Just "Sparta", Nothing, Just "Smaugarian Peeping Tom #7", Just "Woody", Just "1, 1", Just "battles", Just "scores", Just "research", Just "designs", Just "relations", Just "Laser" ])
        , test "a battle is a place first, then its recording, until another message" <|
            \() ->
                let
                    about id =
                        { text = "", from = Nothing, to = Nothing, goto = Just (GotoBattle id { x = 1, y = 1 }), topic = 1, filtered = False }

                    list =
                        [ about 7, about 7 ]

                    battle =
                        { id = 7
                        , position = { x = 1, y = 1 }
                        , planet = Nothing
                        , sides = 2
                        , ours = { units = 1, dead = 0, starbase = False }
                        , theirs = { units = 1, dead = 0, starbase = False }
                        , classes = []
                        , tokens = []
                        , phases = []
                        }

                    start =
                        Messages.init Dict.empty list

                    after =
                        Messages.followed start
                in
                Decode.decodeString Turn.decoder Example.turn
                    |> Result.map
                        (\turn ->
                            [ ( start, 7 ), ( after, 7 ), ( after, 8 ), ( Messages.move list Next after, 7 ) ]
                                |> List.map (\( state, id ) -> Messages.target { turn | battles = [ battle ] } state (about id) |> Maybe.map (describeTarget turn))
                        )
                    |> Expect.equal (Ok [ Just "1, 1", Just "recording 7", Just "1, 1", Just "1, 1" ])
        , test "the names of the planets and fleets of a message can be clicked" <|
            \() ->
                let
                    about goto content =
                        { text = content, from = Nothing, to = Nothing, goto = goto, topic = 1, filtered = False }

                    sparta =
                        Just (GotoProduction (PlanetId 12))

                    hen =
                        Just (GotoFleet 0 2)
                in
                Decode.decodeString Turn.decoder Example.turn
                    |> Result.map
                        (\turn ->
                            [ about sparta "The production queue on Sparta is empty."
                            , about sparta "Spartan ships are at Sparta."
                            , about hen "Little Hen #3 has unloaded 11kT of Germanium to Sparta."
                            , about Nothing "Sparta and Elder"
                            , about (Just (GotoBattle 0 { x = 1201, y = 1307 })) "There was a battle at Sparta."
                            , about sparta "Nothing is named."
                            , about (Just GotoScores) "Sparta"
                            , (\content -> { content | from = Just 1 }) (about sparta "Sparta is mine.")
                            ]
                                |> List.map (Messages.parts turn >> List.map (describePart turn) >> String.concat)
                        )
                    |> Expect.equal
                        (Ok
                            [ "The production queue on [Sparta] is empty."
                            , "Spartan ships are at [Sparta]."
                            , "[Little Hen #3] has unloaded 11kT of Germanium to [Sparta -> Sparta]."
                            , "[Sparta -> Sparta] and [Elder -> Elder]"
                            , "There was a battle at [Sparta]."
                            , "Nothing is named."
                            , "Sparta"
                            , "Sparta is mine."
                            ]
                        )
        , test "the production is first a planet" <|
            \() ->
                let
                    about =
                        { text = "", from = Nothing, to = Nothing, goto = Just (GotoProduction (PlanetId 12)), topic = 63, filtered = False }

                    start =
                        Messages.init Dict.empty [ about ]
                in
                Decode.decodeString Turn.decoder Example.turn
                    |> Result.map (\turn -> List.map (\state -> Messages.target turn state about |> Maybe.map (describeTarget turn)) [ start, Messages.followed start ])
                    |> Expect.equal (Ok [ Just "Sparta", Just "production of Sparta" ])
        ]


describePart : Turn.Turn -> { text : String, link : Maybe Messages.Link } -> String
describePart turn { text, link } =
    case link of
        Just Messages.AsGoto ->
            "[" ++ text ++ "]"

        Just (Messages.To object) ->
            "[" ++ text ++ " -> " ++ Object.name turn object ++ "]"

        Nothing ->
            text


describeTarget : Turn.Turn -> Messages.Target -> String
describeTarget turn found =
    case found of
        Messages.OnMap object ->
            Object.name turn object

        Messages.Place { x, y } ->
            String.fromInt x ++ ", " ++ String.fromInt y

        Messages.BattlesReport ->
            "battles"

        Messages.ScoresReport ->
            "scores"

        Messages.ResearchDialog ->
            "research"

        Messages.DesignsDialog ->
            "designs"

        Messages.RelationsDialog ->
            "relations"

        Messages.Browser name ->
            name

        Messages.Production { name } ->
            "production of " ++ name

        Messages.Recording { id } ->
            "recording " ++ String.fromInt id


move : Move -> Messages.State -> Messages.State
move =
    Messages.move messages
