module Messages exposing (Move(..), State, current, init, move, showAll, target, view)

{-| What the game and the other players tell the player, one message at a time, as the messages pane of the original.
-}

import Html exposing (Html, button, div, p, section, span, text)
import Html.Attributes exposing (attribute, class, classList, disabled, title)
import Html.Events exposing (on, onClick)
import Json.Decode as Decode
import Map.Object as Object exposing (Object)
import Svg exposing (svg)
import Svg.Attributes as Attributes
import Turn exposing (Goto(..), Message, Turn)


{-| `shown` is the place of a message in the list, nothing when there is none to show. `all` is to show also the
messages that the player filters.
-}
type alias State =
    { shown : Maybe Int
    , all : Bool
    }


type Move
    = Previous
    | Next
    | First
    | Last


init : List Message -> State
init messages =
    move messages First { shown = Nothing, all = False }


{-| Without a message in this direction, nothing changes.
-}
move : List Message -> Move -> State -> State
move messages direction state =
    let
        visible =
            messages
                |> List.indexedMap Tuple.pair
                |> List.filter (\( _, message ) -> state.all || not message.filtered)
                |> List.map Tuple.first

        place =
            Maybe.withDefault -1 state.shown

        found =
            case direction of
                Previous ->
                    List.filter (\index -> index < place) visible |> last

                Next ->
                    List.filter (\index -> index > place) visible |> List.head

                First ->
                    List.head visible

                Last ->
                    last visible
    in
    case found of
        Just _ ->
            { state | shown = found }

        Nothing ->
            state


last : List a -> Maybe a
last =
    List.reverse >> List.head


{-| The message on the screen stays, unless it has to be hidden.
-}
showAll : List Message -> Bool -> State -> State
showAll messages all state =
    let
        changed =
            { state | all = all }
    in
    case current messages changed of
        Just message ->
            if message.filtered && not all then
                init messages

            else
                changed

        Nothing ->
            move messages First changed


current : List Message -> State -> Maybe Message
current messages state =
    state.shown |> Maybe.andThen (\place -> messages |> List.drop place |> List.head)


{-| What a message is about, when the map has it.
-}
target : Turn -> Message -> Maybe Object
target turn message =
    case message.goto of
        Just (GotoPlanet id) ->
            Turn.planetWith id turn |> Maybe.map Object.Planet

        Just (GotoFleet owner number) ->
            turn.fleets |> List.filter (\fleet -> fleet.owner == owner && fleet.number == number) |> List.head |> Maybe.map Object.Fleet

        Just (GotoPlace place) ->
            Object.at place turn |> List.head

        Nothing ->
            Nothing


view : { move : Move -> msg, showAll : Bool -> msg, select : Object -> msg } -> Turn -> State -> Html msg
view messages turn state =
    let
        shown =
            current turn.messages state

        object =
            Maybe.andThen (target turn) shown

        can direction =
            (move turn.messages direction state).shown /= state.shown
    in
    section [ class "flex flex-col gap-2 pb-4", attribute "aria-label" "Messages" ]
        [ div [ class "flex items-center gap-1" ]
            [ p [ class "grow text-sm opacity-70" ] [ text (count turn.messages state) ]
            , if List.any .filtered turn.messages then
                button
                    [ class "btn btn-sm btn-square"
                    , title (glassTitle state.all)
                    , attribute "aria-label" (glassTitle state.all)
                    , onClick (messages.showAll (not state.all))
                    ]
                    [ glass state.all ]

              else
                text ""
            ]
        , div [ class "min-h-20 max-h-40 overflow-y-auto bg-base-100 p-2 whitespace-pre-line", attribute "aria-live" "polite" ]
            (case shown of
                Just message ->
                    [ if message.filtered then
                        p [ class "text-warning" ] [ text "FILTERED" ]

                      else
                        text ""
                    , text (mail turn message ++ message.text)
                    ]

                Nothing ->
                    if List.isEmpty turn.messages then
                        []

                    else
                        [ text "All the messages you have been sent this year are filtered out. If you want to view these messages, click on the magnifying glass." ]
            )
        , div [ class "join" ]
            [ viewMove "Prev" (can Previous) (messages.move Previous) (messages.move First)
            , button
                (class "join-item grow btn btn-sm"
                    :: (case object of
                            Just found ->
                                [ onClick (messages.select found) ]

                            Nothing ->
                                [ disabled True ]
                       )
                )
                [ text "Goto" ]
            , viewMove "Next" (can Next) (messages.move Next) (messages.move Last)
            ]
        ]


{-| With Shift, it goes to the end.
-}
viewMove : String -> Bool -> msg -> msg -> Html msg
viewMove name possible one end =
    button
        [ class "join-item grow btn btn-sm"
        , classList [ ( "btn-primary", possible && name == "Next" ) ]
        , disabled (not possible)
        , on "click"
            (Decode.field "shiftKey" Decode.bool
                |> Decode.map
                    (\shift ->
                        if shift then
                            end

                        else
                            one
                    )
            )
        ]
        [ text name ]


count : List Message -> State -> String
count messages state =
    if List.isEmpty messages then
        "Messages: (none)"

    else
        "Messages: " ++ String.fromInt (state.shown |> Maybe.map ((+) 1) |> Maybe.withDefault 0) ++ " of " ++ String.fromInt (List.length messages)


{-| The first lines of what another player wrote.
-}
mail : Turn -> Message -> String
mail turn message =
    case message.from of
        Just sender ->
            "From: "
                ++ Turn.playerName turn sender
                ++ "\nTo: "
                ++ (message.to |> Maybe.map (Turn.playerName turn) |> Maybe.withDefault "Everybody")
                ++ "\n"

        Nothing ->
            ""


glassTitle : Bool -> String
glassTitle all =
    if all then
        "Hide filtered messages"

    else
        "Show all messages"


{-| With a plus when all the messages are visible, else a minus, as in the original.
-}
glass : Bool -> Html msg
glass all =
    span [ attribute "aria-hidden" "true" ]
        [ svg [ Attributes.viewBox "0 0 20 20", Attributes.width "20", Attributes.height "20", Attributes.fill "none", Attributes.stroke "currentColor", Attributes.strokeWidth "1.8" ]
            [ Svg.circle [ Attributes.cx "8.5", Attributes.cy "8.5", Attributes.r "5.5" ] []
            , Svg.path
                [ Attributes.d
                    ("M12.6 12.6 L17.5 17.5 M6 8.5 H11"
                        ++ (if all then
                                " M8.5 6 V11"

                            else
                                ""
                           )
                    )
                ]
                []
            ]
        ]
