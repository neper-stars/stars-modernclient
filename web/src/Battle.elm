module Battle exposing (Board, Fighter, at, fighter, forward, onSquare, rounds)

{-| A battle, phase after phase, as SetVCRBoard in vcr.c of the original.
-}

import Array exposing (Array)
import Turn exposing (Battle, BattlePhase, Square, Tactic, Token, TokenState)


{-| `phase` is 0 before anyone moves: then nobody acts. `next` are the phases that come.
-}
type alias Board =
    { phase : Int
    , action : Maybe BattlePhase
    , fighters : Array Fighter
    , next : List BattlePhase
    }


{-| A token now. `square` is Nothing once it left the battle. `state` is after the attack of the phase, that destroyed the
`lost` ships.
-}
type alias Fighter =
    { token : Token
    , square : Maybe Square
    , tactic : Tactic
    , toLeave : Int
    , state : TokenState
    , lost : Int
    }


at : Battle -> Int -> Board
at { tokens, phases } phase =
    let
        first token =
            { token = token, square = Just token.square, tactic = token.tactic, toLeave = token.toLeave, state = token.state, lost = 0 }

        start =
            { phase = 0, action = Nothing, fighters = tokens |> List.map first |> Array.fromList, next = phases }
    in
    List.foldl (\_ board -> forward board) start (List.repeat (clamp 0 (List.length phases) phase) ())


{-| Nothing changes after the last phase.
-}
forward : Board -> Board
forward board =
    case board.next of
        action :: others ->
            { phase = board.phase + 1
            , action = Just action
            , fighters =
                List.foldl change (Array.map (\one -> { one | lost = 0 }) board.fighters) action.changes
                    |> alter action.token (\one -> { one | square = action.square, tactic = action.tactic, toLeave = action.toLeave })
            , next = others
            }

        [] ->
            board


change : ( Int, TokenState ) -> Array Fighter -> Array Fighter
change ( token, state ) =
    alter token (\one -> { one | state = state, lost = one.state.ships - state.ships })


alter : Int -> (a -> a) -> Array a -> Array a
alter place f list =
    case Array.get place list of
        Just value ->
            Array.set place (f value) list

        Nothing ->
            list


fighter : Int -> Board -> Maybe Fighter
fighter token { fighters } =
    Array.get token fighters


{-| With their places among the tokens. Those destroyed in this phase are still there.
-}
onSquare : Square -> Board -> List ( Int, Fighter )
onSquare square { fighters } =
    Array.toIndexedList fighters |> List.filter (\( _, one ) -> one.square == Just square && one.state.ships + one.lost > 0)


rounds : Battle -> Int
rounds { phases } =
    phases |> List.map .round |> List.maximum |> Maybe.withDefault 1
