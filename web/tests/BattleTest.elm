module BattleTest exposing (suite)

import Battle
import BattleVcr exposing (Msg(..), State)
import Expect
import Test exposing (Test, describe, test)
import Turn exposing (Battle, BattlePhase, Deflected(..), Prey(..), ShipClass(..), Shot, Square, Tactic(..), Token, TokenState, Weapon(..))
import Volley exposing (Bang(..))


ships : Int -> TokenState
ships count =
    { ships = count, armor = 20 * count, shields = 0, damaged = 0, damage = 0 }


token : Int -> Square -> Int -> Token
token owner square count =
    { owner = owner
    , design = 0
    , starbase = False
    , name = "Token"
    , hull = "Scout"
    , class = Just Scout
    , square = square
    , initiative = 1
    , moves = 4
    , jamming = 0
    , primary = AnyPrey
    , secondary = NoPrey
    , tactic = MaximizeDamage
    , toLeave = 0
    , state = ships count
    }


move : Int -> Int -> Maybe Square -> BattlePhase
move round who square =
    { round = round, token = who, square = square, tactic = MaximizeDamage, toLeave = 0, attack = Nothing, changes = [] }


{-| The first one comes closer, destroys one of the two ships of the second one, that leaves.
-}
battle : Battle
battle =
    let
        near =
            Just { x = 3, y = 5 }

        attack =
            { target = 1, shields = 0, armor = 20, killed = 1, deflected = NoneDeflected, shots = [ shot Torpedo ] }

        phase =
            move 1 0 near
    in
    { id = 1
    , position = { x = 1000, y = 1000 }
    , planet = Nothing
    , sides = 2
    , ours = { units = 1, dead = 0, starbase = False }
    , theirs = { units = 2, dead = 1, starbase = False }
    , classes = []
    , tokens = [ token 0 { x = 1, y = 4 } 1, token 1 { x = 8, y = 5 } 2 ]
    , phases = [ phase, { phase | attack = Just attack, changes = [ ( 1, ships 1 ) ] }, move 2 1 Nothing ]
    }


shot : Weapon -> Shot
shot weapon =
    { token = 1, weapon = weapon, hit = True, kills = True }


after : List Msg -> State
after =
    List.foldl BattleVcr.update (BattleVcr.init 2 battle)


phases : List Msg -> List Int
phases =
    List.foldl (\msg ( state, seen ) -> ( BattleVcr.update msg state, (BattleVcr.update msg state).board.phase :: seen )) ( BattleVcr.init 2 battle, [] )
        >> Tuple.second
        >> List.reverse


suite : Test
suite =
    describe "Battles"
        [ test "are the same phase by phase or at once, and stop at the ends" <|
            \() ->
                List.range 1 5
                    |> List.map (\phase -> Battle.at battle phase)
                    |> Expect.equal (List.range 1 5 |> List.map (\phase -> List.foldl (always Battle.forward) (Battle.at battle 0) (List.repeat phase ())))
        , test "keep the ships that a phase destroys until the next one, and lose the token that leaves" <|
            \() ->
                List.range 0 3
                    |> List.map
                        (\phase ->
                            Battle.at battle phase |> Battle.onSquare { x = 8, y = 5 } |> List.map (\( place, one ) -> ( place, one.state.ships, one.lost ))
                        )
                    |> Expect.equal [ [ ( 1, 2, 0 ) ], [ ( 1, 2, 0 ) ], [ ( 1, 1, 1 ) ], [] ]
        , test "the buttons go through the phases" <|
            \() ->
                phases [ Back 1, Forward 1, Forward 10, Forward 1, Back 1, Begin, End ]
                    |> Expect.equal [ 0, 1, 3, 3, 2, 0, 3 ]
        , test "looks at the token that acts, and at nothing when it leaves" <|
            \() ->
                [ [], [ Forward 1 ], [ End ] ]
                    |> List.map (after >> (\state -> ( state.token, state.square )))
                    |> Expect.equal [ ( Just 0, Just { x = 1, y = 4 } ), ( Just 0, Just { x = 3, y = 5 } ), ( Nothing, Nothing ) ]
        , test "plays at once, then after the pause and the flight, until the end" <|
            \() ->
                -- 450 ms between the phases, and 5 squares of 8 images of 25 ms
                phases [ PlayOrPause, Elapsed 449, Elapsed 1, Elapsed 1449, Elapsed 1, Elapsed 10000, PlayOrPause ]
                    |> Expect.equal [ 1, 1, 2, 2, 3, 3, 3 ]
        , test "stops with the same button, and with the others" <|
            \() ->
                [ [ PlayOrPause ], [ PlayOrPause, PlayOrPause ], [ PlayOrPause, Forward 1 ], [ PlayOrPause, Back 1 ], [ End, PlayOrPause ] ]
                    |> List.map (after >> .playing)
                    |> Expect.equal [ True, False, False, False, False ]
        , test "the torpedoes only fly when the battle goes on" <|
            \() ->
                [ [ Forward 1, Forward 1 ], [ Forward 2 ], [ End, Back 1 ] ]
                    |> List.map (after >> .flies)
                    |> Expect.equal [ True, False, False ]
        , describe "Shots"
            [ test "a beam is there at once, from the sides that see the target" <|
                \() ->
                    Volley.frame 2 0 [ { from = { x = 0, y = 0 }, to = { x = 2, y = 0 }, shot = shot Beam } ]
                        |> (\{ lines, bangs, torpedo } -> ( List.map (.from >> rounded) lines, List.map (.to >> rounded) lines, ( List.map Tuple.first bangs, torpedo ) ))
                        |> Expect.equal ( [ ( 32, 11 ), ( 32, 53 ) ], [ ( 160, 32 ), ( 160, 32 ) ], ( [ Small, Big ], Nothing ) )
            , test "torpedoes fly one after the other, and hit" <|
                \() ->
                    let
                        aim =
                            { from = { x = 0, y = 0 }, to = { x = 1, y = 1 }, shot = shot Torpedo }

                        missed =
                            { aim | shot = { token = 1, weapon = Torpedo, hit = False, kills = False } }
                    in
                    [ 0, 199, 200, 399, 400 ]
                        |> List.map (\time -> Volley.frame 2 time [ aim, missed ])
                        |> List.map (\{ bangs, torpedo } -> ( List.map Tuple.first bangs, Maybe.map Tuple.first torpedo ))
                        |> Expect.equal [ ( [], Just 0 ), ( [], Just 7 ), ( [ Medium ], Just 0 ), ( [ Medium ], Just 7 ), ( [ Medium, Big, Small ], Nothing ) ]
            , test "nothing flies at the highest speed, nor inside a square" <|
                \() ->
                    [ ( 5, 3 ), ( 1, 0 ), ( 1, 3 ) ]
                        |> List.map (\( speed, x ) -> Volley.flight speed [ { from = { x = 0, y = 0 }, to = { x = x, y = 0 }, shot = shot Torpedo } ])
                        |> Expect.equal [ 0, 0, 840 ]
            ]
        ]


rounded : Volley.Spot -> ( Int, Int )
rounded { x, y } =
    ( round x, round y )
