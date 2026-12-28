module KeyboardTest exposing (suite)

import Expect
import Keyboard exposing (Action(..), Key)
import Messages
import Settings exposing (Switch(..), View(..))
import Test exposing (Test, describe, test)


press : String -> String -> Key
press code key =
    { code = code, key = key, shift = False, ctrl = False, repeated = False }


shifted : Key -> Key
shifted key =
    { key | shift = True }


repeated : Key -> Key
repeated key =
    { key | repeated = True }


suite : Test
suite =
    describe "Keyboard.action"
        [ test "F4, F6 and F7 open the designs, the battle plans and the relations, as in the original" <|
            \() ->
                [ press "F4" "F4", press "F6" "F6", press "F7" "F7" ]
                    |> List.map Keyboard.action
                    |> Expect.equal [ Just OpenDesigner, Just OpenBattlePlans, Just OpenRelations ]
        , test "views and switches of the original" <|
            \() ->
                [ press "Digit1" "1", press "Digit6" "6", press "Digit7" "7", press "Digit0" "0", press "Digit0" ")" |> shifted ]
                    |> List.map Keyboard.action
                    |> Expect.equal [ Just (SetView Normal), Just (SetView NoPlayers), Just (Flip Scanners), Just (Flip Names), Just (Flip Ships) ]
        , test "digits work without Shift on a French keyboard, even the one that writes a minus" <|
            \() ->
                [ press "Digit1" "&", press "Digit6" "-", press "Digit0" "à" ]
                    |> List.map Keyboard.action
                    |> Expect.equal [ Just (SetView Normal), Just (SetView NoPlayers), Just (Flip Names) ]
        , test "zooms with any key that writes the sign" <|
            \() ->
                [ press "Equal" "+" |> shifted, press "Equal" "=", press "NumpadAdd" "+", press "Minus" "-", press "NumpadSubtract" "-" ]
                    |> List.map Keyboard.action
                    |> Expect.equal [ Just ZoomIn, Just ZoomIn, Just ZoomIn, Just ZoomOut, Just ZoomOut ]
        , test "the arrows alone are for the messages" <|
            \() ->
                [ press "ArrowUp" "ArrowUp", press "ArrowUp" "ArrowUp" |> shifted ]
                    |> List.map Keyboard.action
                    |> Expect.equal [ Just (MoveMessage Messages.Previous), Just (Pan 0 1) ]
        , test "a key held down zooms and moves, but does not blink the switches" <|
            \() ->
                [ press "NumpadAdd" "+", press "ArrowLeft" "ArrowLeft" |> shifted, press "Digit7" "7", press "KeyV" "v" ]
                    |> List.map (repeated >> Keyboard.action)
                    |> Expect.equal [ Just ZoomIn, Just (Pan 1 0), Nothing, Nothing ]
        ]
