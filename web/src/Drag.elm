module Drag exposing (Handlers, Point, cover, handle, notFromHere, onMouseDown)

{-| Moving something with the mouse or with a finger. The mouse goes over the whole page: a cover receives its events. Those
of a finger stay with what it touched first, that must not scroll.
-}

import Html exposing (Attribute, Html, div)
import Html.Attributes exposing (class)
import Html.Events exposing (on, stopPropagationOn)
import Json.Decode as Decode exposing (Decoder)


{-| In the window.
-}
type alias Point =
    { x : Float, y : Float }


type alias Handlers msg =
    { start : msg
    , move : Point -> msg
    , end : msg
    , cancel : msg
    }


{-| What a finger can take, and a mouse too.
-}
handle : Handlers msg -> List (Attribute msg)
handle { start, move, end, cancel } =
    [ class "touch-none"
    , stopPropagationOn "pointerdown" (mainButton (Decode.succeed ( start, True )))
    , on "pointermove" (byTouch (Decode.map move point))
    , on "pointerup" (byTouch (Decode.succeed end))
    , on "pointercancel" (byTouch (Decode.succeed cancel))
    ]


{-| For what scrolls with a finger.
-}
onMouseDown : msg -> Attribute msg
onMouseDown msg =
    on "pointerdown" (mainButton (byMouse (Decode.succeed msg)))


{-| For the buttons inside it.
-}
notFromHere : msg -> Attribute msg
notFromHere ignored =
    stopPropagationOn "pointerdown" (Decode.succeed ( ignored, True ))


{-| Over the whole page while something moves.
-}
cover : { move : Point -> msg, end : msg, cancel : msg, cursor : String } -> Html msg
cover { move, end, cancel, cursor } =
    div
        [ class "fixed inset-0 z-50 select-none touch-none"
        , class cursor

        -- The button can be released out of the window
        , on "pointermove"
            (Decode.field "buttons" Decode.int
                |> Decode.andThen
                    (\buttons ->
                        if buttons == 0 then
                            Decode.succeed end

                        else
                            Decode.map move point
                    )
            )
        , on "pointerup" (Decode.succeed end)
        , on "pointercancel" (Decode.succeed cancel)
        ]
        []


point : Decoder Point
point =
    Decode.map2 Point (Decode.field "clientX" Decode.float) (Decode.field "clientY" Decode.float)


mainButton : Decoder a -> Decoder a
mainButton decoder =
    Decode.field "button" Decode.int
        |> Decode.andThen
            (\button ->
                if button == 0 then
                    decoder

                else
                    Decode.fail "another button"
            )


byTouch : Decoder a -> Decoder a
byTouch =
    byPointer ((/=) "mouse")


byMouse : Decoder a -> Decoder a
byMouse =
    byPointer ((==) "mouse")


byPointer : (String -> Bool) -> Decoder a -> Decoder a
byPointer wanted decoder =
    Decode.field "pointerType" Decode.string
        |> Decode.andThen
            (\kind ->
                if wanted kind then
                    decoder

                else
                    Decode.fail "another pointer"
            )
