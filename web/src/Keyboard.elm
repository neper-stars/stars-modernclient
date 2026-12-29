module Keyboard exposing (Action(..), Key, action, isGlobal, own, subscription)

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
    | OpenFind
    | OpenShortcuts
    | OpenTechnologies
    | OpenNextReport
    | OpenResearch
    | OpenRace
    | OpenScores
    | Rename
    | ChangeProduction
    | Generate
    | Step { next : Bool, starbase : Bool }
    | StepWarp Int
    | StepOthersFleet { next : Bool }


{-| `code` is the place of the key on the keyboard, and `key` what it writes.
-}
type alias Key =
    { code : String
    , key : String
    , shift : Bool
    , ctrl : Bool
    , repeated : Bool
    }


{-| Digits are found by their place, as in the original: on French keyboards they need Shift to be written.
-}
action : Key -> Maybe Action
action ({ key, ctrl, repeated } as pressed) =
    if ctrl then
        if String.toLower key == "f" && not repeated then
            Just OpenFind

        else
            Nothing

    else
        alone pressed


alone : Key -> Maybe Action
alone { code, key, shift, repeated } =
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

                ( "f1", False ) ->
                    once OpenShortcuts

                ( "f2", False ) ->
                    once OpenTechnologies

                ( "f3", False ) ->
                    once OpenNextReport

                ( "f4", False ) ->
                    once OpenDesigner

                ( "f5", False ) ->
                    once OpenResearch

                ( "f6", False ) ->
                    once OpenBattlePlans

                ( "f7", False ) ->
                    once OpenRelations

                ( "f8", False ) ->
                    once OpenRace

                ( "f9", False ) ->
                    once Generate

                ( "f10", False ) ->
                    once OpenScores

                ( "n", _ ) ->
                    Just (Step { next = True, starbase = shift })

                ( "p", _ ) ->
                    Just (Step { next = False, starbase = shift })

                ( "r", _ ) ->
                    once Rename

                ( "q", _ ) ->
                    once ChangeProduction

                ( ",", _ ) ->
                    Just (StepWarp -1)

                ( ".", _ ) ->
                    Just (StepWarp 1)

                ( "[", _ ) ->
                    Just (StepOthersFleet { next = False })

                ( "]", _ ) ->
                    Just (StepOthersFleet { next = True })

                _ ->
                    Nothing


{-| Those that open something, from any page.
-}
isGlobal : Action -> Bool
isGlobal wanted =
    List.member wanted [ OpenFind, OpenShortcuts, OpenTechnologies, OpenNextReport, OpenDesigner, OpenResearch, OpenBattlePlans, OpenRelations, OpenRace, OpenScores, Generate ]


{-| Those that a browser also uses, or could.
-}
own : List { key : String, ctrl : Bool }
own =
    { key = "f", ctrl = True } :: List.map (\number -> { key = "f" ++ String.fromInt number, ctrl = False }) (List.range 1 10)


{-| With the map, all of them. Without it, only the global ones.
-}
subscription : { onMap : Bool } -> Sub Action
subscription { onMap } =
    decoder
        |> Decode.andThen
            (\wanted ->
                if onMap || isGlobal wanted then
                    Decode.succeed wanted

                else
                    Decode.fail "only for the map"
            )
        |> Browser.Events.onKeyDown


isFunctionKey : String -> Bool
isFunctionKey key =
    String.startsWith "F" key && String.length key > 1


{-| Fails, so that nothing happens, for other keys, for the shortcuts of the browser and when the player writes
in a field. A choice, that has the focus after a click, only keeps the keys that change it. Enter also presses the button
that has the focus.
-}
decoder : Decoder Action
decoder =
    Decode.field "altKey" Decode.bool
        |> Decode.andThen
            (\alt ->
                if alt then
                    Decode.fail "a shortcut of the browser"

                else
                    Decode.map2 Tuple.pair
                        (Decode.at [ "target", "tagName" ] Decode.string)
                        (Decode.maybe (Decode.at [ "target", "type" ] Decode.string))
            )
        |> Decode.andThen
            (\( tag, kind ) ->
                let
                    isField =
                        List.member tag [ "INPUT", "SELECT", "TEXTAREA" ]

                    isChoice =
                        List.member kind [ Just "radio", Just "checkbox", Just "select-one" ]
                in
                if isField && not isChoice then
                    Decode.fail "a field"

                else
                    Decode.map5 Key
                        (Decode.field "code" Decode.string)
                        (Decode.field "key" Decode.string)
                        (Decode.field "shiftKey" Decode.bool)
                        (Decode.map2 (||) (Decode.field "ctrlKey" Decode.bool) (Decode.field "metaKey" Decode.bool))
                        (Decode.field "repeat" Decode.bool)
                        |> Decode.andThen
                            (\pressed ->
                                if tag == "BUTTON" && pressed.key == "Enter" then
                                    Decode.fail "a button"

                                else if isField && not (isFunctionKey pressed.key) then
                                    Decode.fail "a key of the choice"

                                else
                                    Decode.succeed pressed
                            )
            )
        |> Decode.andThen (action >> Maybe.map Decode.succeed >> Maybe.withDefault (Decode.fail "another key"))
