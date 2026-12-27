module Keyboard exposing (Action(..), Key, action, subscription)

{-| Keys of the original game (FHandleKey and FHandleChar of stars.c), and Shift with the arrows to move the map:
the arrows alone are for the messages.
-}

import Browser.Events
import Json.Decode as Decode exposing (Decoder)
import Messages
import Settings exposing (Switch(..), View(..))


type Action
    = SetView View
    | Flip Switch
    | ZoomIn
    | ZoomOut
    | Pan Float Float
    | Locate
    | SelectFirst
    | MoveMessage Messages.Move
    | GotoMessage
    | DeleteWaypoint { previous : Bool }
    | OpenDesigner
    | OpenBattlePlans
    | OpenRelations


{-| `code` is the place of the key on the keyboard, and `key` what it writes.
-}
type alias Key =
    { code : String
    , key : String
    , shift : Bool
    , repeated : Bool
    }


{-| Digits are found by their place, as in the original: on French keyboards they need Shift to be written.
-}
action : Key -> Maybe Action
action { code, key, shift, repeated } =
    let
        once result =
            if repeated then
                Nothing

            else
                Just result
    in
    case code of
        "Digit1" ->
            once (SetView Normal)

        "Digit2" ->
            once (SetView Surface)

        "Digit3" ->
            once (SetView Concentration)

        "Digit4" ->
            once (SetView Value)

        "Digit5" ->
            once (SetView Population)

        "Digit6" ->
            once (SetView NoPlayers)

        "Digit7" ->
            once (Flip Scanners)

        "Digit8" ->
            once (Flip Minefields)

        "Digit9" ->
            once (Flip Routes)

        "Digit0" ->
            once
                (Flip
                    (if shift then
                        Ships

                     else
                        Names
                    )
                )

        _ ->
            case ( String.toLower key, shift ) of
                ( "+", _ ) ->
                    Just ZoomIn

                -- The same key without Shift on American keyboards
                ( "=", False ) ->
                    Just ZoomIn

                ( "-", _ ) ->
                    Just ZoomOut

                ( "v", _ ) ->
                    once Locate

                ( "f", _ ) ->
                    once SelectFirst

                ( "arrowleft", True ) ->
                    Just (Pan 1 0)

                ( "arrowright", True ) ->
                    Just (Pan -1 0)

                ( "arrowup", True ) ->
                    Just (Pan 0 1)

                ( "arrowdown", True ) ->
                    Just (Pan 0 -1)

                ( "arrowup", False ) ->
                    Just (MoveMessage Messages.Previous)

                ( "arrowdown", False ) ->
                    Just (MoveMessage Messages.Next)

                ( "home", False ) ->
                    Just (MoveMessage Messages.First)

                ( "end", False ) ->
                    Just (MoveMessage Messages.Last)

                ( "enter", False ) ->
                    once GotoMessage

                ( "delete", False ) ->
                    Just (DeleteWaypoint { previous = False })

                ( "backspace", False ) ->
                    Just (DeleteWaypoint { previous = True })

                ( "f4", False ) ->
                    once OpenDesigner

                ( "f6", False ) ->
                    once OpenBattlePlans

                ( "f7", False ) ->
                    once OpenRelations

                _ ->
                    Nothing


subscription : Sub Action
subscription =
    Browser.Events.onKeyDown decoder


{-| Fails, so that nothing happens, for other keys, for the shortcuts of the browser and when the player writes
in a field. Enter also presses the button that has the focus.
-}
decoder : Decoder Action
decoder =
    Decode.map3 (\ctrl alt meta -> ctrl || alt || meta)
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "altKey" Decode.bool)
        (Decode.field "metaKey" Decode.bool)
        |> Decode.andThen
            (\modified ->
                if modified then
                    Decode.fail "a shortcut of the browser"

                else
                    Decode.at [ "target", "tagName" ] Decode.string
            )
        |> Decode.andThen
            (\tag ->
                if List.member tag [ "INPUT", "SELECT", "TEXTAREA" ] then
                    Decode.fail "a field"

                else
                    Decode.map4 Key
                        (Decode.field "code" Decode.string)
                        (Decode.field "key" Decode.string)
                        (Decode.field "shiftKey" Decode.bool)
                        (Decode.field "repeat" Decode.bool)
                        |> Decode.andThen
                            (\pressed ->
                                if tag == "BUTTON" && pressed.key == "Enter" then
                                    Decode.fail "a button"

                                else
                                    Decode.succeed pressed
                            )
            )
        |> Decode.andThen (action >> Maybe.map Decode.succeed >> Maybe.withDefault (Decode.fail "another key"))
