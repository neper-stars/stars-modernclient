module Letters exposing (Msg(..), State, init, open, saved, update, view)

{-| What the player writes to the others, in the place of the messages that they read (FFinishPlrMsgEntry and SetMsgTitle in
msgui.c of the original). The messages are orders: there is one for each of them.
-}

import Html exposing (Html, button, div, label, option, p, section, select, span, text, textarea)
import Html.Attributes exposing (attribute, class, disabled, id, maxlength, selected, type_, value)
import Html.Events exposing (on, onClick, onInput, targetValue)
import Json.Decode as Decode
import Order exposing (Letter, Order(..))
import Turn exposing (Turn)


{-| `letter` is on the screen, with what the player types. It is only an order once they leave it. `fresh` is for the
next new ones: the message that the player was reading, and who sent it.
-}
type alias State =
    { isOpen : Bool
    , letter : Letter
    , fresh : { to : Maybe Int, reply : Maybe Int }
    }


type Msg
    = ChangeText String
    | ChangeReceiver (Maybe Int)
    | Keep
    | Previous
    | Next
    | Delete
    | Done


init : State
init =
    { isOpen = False, letter = { id = 1, to = Nothing, reply = Nothing, text = "" }, fresh = { to = Nothing, reply = Nothing } }


{-| With the message that the player was writing the last time, else with the first one. For a message of a player, with the
answer that they already wrote, else with a new one.
-}
open : List Letter -> { to : Maybe Int, reply : Maybe Int } -> State -> State
open letters fresh state =
    let
        found =
            if fresh.to == Nothing then
                List.filter (.id >> (==) state.letter.id) letters ++ letters

            else
                List.filter (\{ to, reply } -> to == fresh.to && reply == fresh.reply) letters
    in
    show (List.head found) letters { state | isOpen = True, fresh = fresh }


{-| A new one without any.
-}
show : Maybe Letter -> List Letter -> State -> State
show found letters state =
    { state
        | letter =
            case found of
                Just letter ->
                    letter

                Nothing ->
                    { id = 1 + (letters |> List.map .id |> List.maximum |> Maybe.withDefault 0)
                    , to = state.fresh.to
                    , reply = state.fresh.reply
                    , text = ""
                    }
    }


{-| `letters` are those of the orders. Without text, there is no message.
-}
update : { letters : List Letter, longest : Int } -> Msg -> State -> ( State, List Order )
update { letters, longest } msg state =
    let
        letter =
            state.letter

        orders =
            if List.member letter letters || isEmpty letter && place == List.length letters then
                []

            else if isEmpty letter then
                [ SendMessage { letter | text = "" } ]

            else
                [ SendMessage letter ]

        place =
            placeIn letters letter

        kept =
            List.take place letters
                ++ (if isEmpty letter then
                        []

                    else
                        [ letter ]
                   )
                ++ List.drop (place + 1) letters

        go index list =
            show (List.drop (max 0 index) list |> List.head) list state
    in
    case msg of
        ChangeText words ->
            ( { state | letter = { letter | text = fit longest words } }, [] )

        ChangeReceiver to ->
            update { letters = letters, longest = longest } Keep { state | letter = { letter | to = to } }

        Keep ->
            ( state, orders )

        Previous ->
            ( go (place - 1) kept, orders )

        Next ->
            ( go
                (if isEmpty letter then
                    place

                 else
                    place + 1
                )
                kept
            , orders
            )

        Delete ->
            ( go (place - 1) (List.take place letters ++ List.drop (place + 1) letters)
            , if place < List.length letters then
                [ SendMessage { letter | text = "" } ]

              else
                []
            )

        Done ->
            ( { state | isOpen = False }, orders )


{-| As the orders have it. When they have it no more, it has no text.
-}
saved : List Letter -> Letter -> Letter
saved letters letter =
    letters |> List.filter (.id >> (==) letter.id) |> List.head |> Maybe.withDefault { letter | text = "" }


{-| A new one is after the others.
-}
placeIn : List Letter -> Letter -> Int
placeIn letters { id } =
    letters
        |> List.indexedMap Tuple.pair
        |> List.filter (\( _, letter ) -> letter.id == id)
        |> List.head
        |> Maybe.map Tuple.first
        |> Maybe.withDefault (List.length letters)


isEmpty : Letter -> Bool
isEmpty =
    .text >> String.trim >> String.isEmpty


{-| The end of a line counts for two characters.
-}
fit : Int -> String -> String
fit longest words =
    let
        extra =
            String.length words + List.length (String.indexes "\n" words) - longest
    in
    if extra > 0 then
        -- An end of line among the last ones counted for more
        fit longest (String.dropRight (max 1 (extra // 2)) words)

    else
        words


view : (Msg -> msg) -> Html msg -> Turn -> List Letter -> State -> Html msg
view toMsg envelope turn letters { letter } =
    let
        place =
            placeIn letters letter

        receivers =
            Nothing :: (turn.player :: List.map .player turn.diplomacy.relations |> List.sort |> List.map Just)

        receiver index to =
            option [ value (String.fromInt index), selected (to == letter.to) ]
                [ text (to |> Maybe.map (Turn.playerName turn) |> Maybe.withDefault "Everybody") ]

        picked =
            targetValue
                |> Decode.andThen
                    (\index ->
                        case String.toInt index |> Maybe.andThen (\at -> List.drop at receivers |> List.head) of
                            Just to ->
                                Decode.succeed (toMsg (ChangeReceiver to))

                            Nothing ->
                                Decode.fail "not in the list"
                    )

        button_ name attributes =
            button (type_ "button" :: class "join-item grow btn btn-sm" :: attributes) [ text name ]
    in
    section [ class "flex flex-col gap-1 h-full overflow-y-auto", attribute "aria-label" "Messages" ]
        [ div [ class "flex items-center gap-1" ]
            [ p [ class "grow text-sm opacity-70" ]
                [ text ("Send Messages (" ++ String.fromInt (place + 1) ++ " of " ++ String.fromInt (List.length letters) ++ ")") ]
            , envelope
            ]
        , div [ class "flex items-center gap-2" ]
            [ label [ class "grow flex items-center gap-2" ]
                [ span [] [ text "To:" ]
                , select [ class "select select-sm grow w-full pointer-coarse:select-md", on "change" picked ] (List.indexedMap receiver receivers)
                ]
            , button [ type_ "button", class "btn btn-sm", onClick (toMsg Delete), disabled (place == List.length letters && String.isEmpty letter.text) ] [ text "Delete" ]
            ]
        , textarea
            [ id "letter"
            , class "textarea w-full max-md:min-h-28 md:grow min-h-12"
            , attribute "aria-label" "Send Messages"
            , maxlength turn.diplomacy.longestMessage
            , value letter.text
            , onInput (ChangeText >> toMsg)

            -- When the player goes elsewhere, like to submit the turn
            , on "change" (Decode.succeed (toMsg Keep))
            ]
            []
        , div [ class "join" ]
            [ button_ "Prev" [ onClick (toMsg Previous), disabled (place == 0) ]
            , button_ "Done" [ class "btn-primary", onClick (toMsg Done) ]
            , button_ "Next" [ onClick (toMsg Next) ]
            ]
        ]
