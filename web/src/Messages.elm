module Messages exposing (Link(..), Move(..), State, Target(..), current, envelope, filter, followed, init, move, parts, replyTo, showAll, target, view)

{-| What the game and the other players tell the player, one message at a time, as the messages pane of the original.
-}

import Dict exposing (Dict)
import Html exposing (Html, button, div, input, p, section, span, text)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, title, type_)
import Html.Events exposing (on, onCheck, onClick)
import Json.Decode as Decode
import Map.Object as Object exposing (Object)
import Svg exposing (svg)
import Svg.Attributes as Attributes
import Turn exposing (Battle, Goto(..), Message, Planet, Point, Turn)


{-| `shown` is the place of a message in the list, nothing when there is none to show. `all` is to show also the
messages that the player filters. `filters` are the topics that the player hides or shows again, over what the turn says.
`isFollowed` is true once the map shows the place of the message.
-}
type alias State =
    { shown : Maybe Int
    , all : Bool
    , filters : Dict Int Bool
    , isFollowed : Bool
    }


type Move
    = Previous
    | Next
    | First
    | Last


init : Dict Int Bool -> List Message -> State
init filters messages =
    move messages First { shown = Nothing, all = False, filters = filters, isFollowed = False }


isFiltered : State -> Message -> Bool
isFiltered { filters } message =
    Dict.get message.topic filters |> Maybe.withDefault message.filtered


{-| Hides or shows again the messages of the same topic. The one on the screen stays until the player leaves it.
-}
filter : Message -> Bool -> State -> State
filter { topic } filtered state =
    { state | filters = Dict.insert topic filtered state.filters }


{-| Without a message in this direction, nothing changes.
-}
move : List Message -> Move -> State -> State
move messages direction state =
    let
        visible =
            messages
                |> List.indexedMap Tuple.pair
                |> List.filter (\( _, message ) -> state.all || not (isFiltered state message))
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
            { state | shown = found, isFollowed = False }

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
            if isFiltered state message && not all then
                -- The next one, else the previous one, else nothing
                [ Next, Previous ]
                    |> List.map (\direction -> move messages direction changed)
                    |> List.filter (\moved -> moved.shown /= changed.shown)
                    |> List.head
                    |> Maybe.withDefault { changed | shown = Nothing }

            else
                changed

        Nothing ->
            move messages First changed


current : List Message -> State -> Maybe Message
current messages state =
    state.shown |> Maybe.andThen (\place -> messages |> List.drop place |> List.head)


{-| Where the button Goto goes.
-}
type Target
    = OnMap Object
    | Place Point
    | BattlesReport
    | ScoresReport
    | ResearchDialog
    | DesignsDialog
    | RelationsDialog
    | Browser String
    | Recording Battle
    | Production Planet


{-| The player pressed the button Goto.
-}
followed : State -> State
followed state =
    { state | isFollowed = True }


{-| Nothing when the message is about nothing, or about something that the map does not have. A battle is first a place,
then its recording, and the production is first a planet.
-}
target : Turn -> State -> Message -> Maybe Target
target turn state message =
    case message.goto of
        Just (GotoPlanet id) ->
            Turn.planetWith id turn |> Maybe.map (Object.Planet >> OnMap)

        Just (GotoProduction id) ->
            Turn.planetWith id turn
                |> Maybe.map
                    (if state.isFollowed then
                        Production

                     else
                        Object.Planet >> OnMap
                    )

        Just (GotoFleet owner number) ->
            turn.fleets |> List.filter (\fleet -> fleet.owner == owner && fleet.number == number) |> List.head |> Maybe.map (Object.Fleet >> OnMap)

        Just (GotoPlace place) ->
            Object.at place turn |> List.head |> Maybe.map OnMap

        Just (GotoBattle id place) ->
            case ( state.isFollowed, List.filter (\battle -> battle.id == id) turn.battles ) of
                ( True, battle :: _ ) ->
                    Just (Recording battle)

                _ ->
                    Just (atBattle place turn)

        Just GotoBattles ->
            Just BattlesReport

        Just GotoScores ->
            Just ScoresReport

        Just GotoResearch ->
            Just ResearchDialog

        Just GotoDesigns ->
            Just DesignsDialog

        Just GotoRelations ->
            Just RelationsDialog

        Just (GotoTechnology name) ->
            Just (Browser name)

        Nothing ->
            Nothing


{-| What is left there: a fleet of the player, else the planet, else another fleet.
-}
atBattle : Point -> Turn -> Target
atBattle place turn =
    let
        rank object =
            case object of
                Object.Fleet fleet ->
                    if fleet.owner == turn.player then
                        0

                    else
                        3

                Object.Planet _ ->
                    1

                _ ->
                    2
    in
    Object.at place turn |> List.sortBy rank |> List.head |> Maybe.map OnMap |> Maybe.withDefault (Place place)


{-| Where the name of something in a message goes: `AsGoto` is for what the message is about.
-}
type Link
    = AsGoto
    | To Object


{-| The text of a message of the game, with the names of the planets and fleets of the map, that the player can click. The
messages are only text: the names are looked for. No planet has the name of a word of the messages, but for "Hull" in those
about designs: these only have the name of what they are about.
-}
parts : Turn -> Message -> List { text : String, link : Maybe Link }
parts turn message =
    let
        named link object =
            ( Object.name turn object, link object )

        planets =
            List.map Object.Planet turn.planets

        fleets =
            List.map Object.Fleet turn.fleets

        others =
            List.map (named To) (planets ++ fleets)

        about test =
            List.map (named (always AsGoto)) (List.filter test (planets ++ fleets)) ++ others

        isPlanet id object =
            case object of
                Object.Planet planet ->
                    planet.id == id

                _ ->
                    False

        isFleet owner number object =
            case object of
                Object.Fleet fleet ->
                    fleet.owner == owner && fleet.number == number

                _ ->
                    False

        names =
            case ( message.from, message.goto ) of
                ( Just _, _ ) ->
                    []

                ( _, Nothing ) ->
                    others

                ( _, Just (GotoPlanet id) ) ->
                    about (isPlanet id)

                ( _, Just (GotoProduction id) ) ->
                    about (isPlanet id)

                ( _, Just (GotoFleet owner number) ) ->
                    about (isFleet owner number)

                ( _, Just (GotoPlace place) ) ->
                    List.map (named (always AsGoto)) (Object.at place turn) ++ others

                ( _, Just (GotoBattle _ place) ) ->
                    List.map (named (always AsGoto)) (Object.at place turn) ++ others

                ( _, Just (GotoTechnology technology) ) ->
                    [ ( technology, AsGoto ) ]

                _ ->
                    []

        -- Not a part of another word: Mars is not in Marsh
        isWhole start end =
            not (String.any Char.isAlphaNum (String.slice start (start + 1) (" " ++ message.text) ++ String.slice end (end + 1) message.text))

        find ( name, link ) =
            String.indexes name message.text
                |> List.map (\start -> { start = start, end = start + String.length name, link = link })
                |> List.filter (\{ start, end } -> isWhole start end && String.slice start (end + 6) message.text /= "Hull Types")

        plain start end =
            if start < end then
                [ { text = String.slice start end message.text, link = Nothing } ]

            else
                []

        -- The first name, then the longest one: what the message is about comes before the others
        add found ( done, all ) =
            if found.start < done then
                ( done, all )

            else
                ( found.end, all ++ plain done found.start ++ [ { text = String.slice found.start found.end message.text, link = Just found.link } ] )
    in
    names
        |> List.filter (Tuple.first >> String.isEmpty >> not)
        |> List.concatMap find
        |> List.sortBy (\{ start, end } -> ( start, -end ))
        |> List.foldl add ( 0, [] )
        |> (\( done, all ) -> all ++ plain done (String.length message.text))


{-| Who sent the message on the screen, and its place, for the answer. Nothing for a message of the game.
-}
replyTo : List Message -> State -> { to : Maybe Int, reply : Maybe Int }
replyTo messages state =
    let
        sender =
            current messages state |> Maybe.andThen .from
    in
    { to = sender, reply = sender |> Maybe.andThen (always state.shown) }


{-| `write` is Nothing when the player cannot send messages.
-}
view :
    { move : Move -> msg
    , showAll : Bool -> msg
    , filter : Message -> Bool -> msg
    , goto : Target -> msg
    , show : Object -> msg
    , write : Maybe msg
    }
    -> Turn
    -> State
    -> Html msg
view messages turn state =
    let
        isMail =
            (replyTo turn.messages state).to /= Nothing

        shown =
            current turn.messages state

        found =
            if hidden then
                Nothing

            else
                Maybe.andThen (target turn state) shown

        filtered =
            Maybe.map (isFiltered state) shown |> Maybe.withDefault False

        hidden =
            filtered && not state.all

        can direction =
            (move turn.messages direction state).shown /= state.shown
    in
    section [ class "flex flex-col gap-1 h-full", attribute "aria-label" "Messages" ]
        [ div [ class "flex items-center gap-1" ]
            [ case shown |> Maybe.andThen (\message -> onlyFromGame message) of
                Just message ->
                    input
                        [ type_ "checkbox"
                        , class "checkbox checkbox-xs"
                        , checked (not filtered)
                        , title "Filter these types of messages"
                        , attribute "aria-label" "Filter these types of messages"
                        , onCheck (\wanted -> messages.filter message (not wanted))
                        ]
                        []

                Nothing ->
                    text ""
            , p [ class "grow text-sm opacity-70" ] [ text (count turn.messages state) ]
            , if List.any (isFiltered state) turn.messages then
                button
                    [ class "btn btn-sm btn-square"
                    , title (glassTitle state.all)
                    , attribute "aria-label" (glassTitle state.all)
                    , onClick (messages.showAll (not state.all))
                    ]
                    [ glass state.all ]

              else
                text ""
            , messages.write |> Maybe.map (envelope False) |> Maybe.withDefault (text "")
            ]
        , div [ class "max-md:min-h-20 max-md:max-h-40 md:grow min-h-0 overflow-y-auto bg-base-100 px-2 py-1 text-sm whitespace-pre-line", attribute "aria-live" "polite" ]
            (case shown of
                Just message ->
                    [ if filtered then
                        p [ class "text-warning" ] [ text "FILTERED" ]

                      else
                        text ""
                    , if hidden then
                        text "This message type has been filtered out and will not be shown by default anymore. You will still be sent these messages and to show them, click on the magnifying glass."

                      else
                        span []
                            (text (mail turn message)
                                :: List.map
                                    (\one ->
                                        case ( one.link, found ) of
                                            ( Just (To object), _ ) ->
                                                viewLink (messages.show object) one.text

                                            ( Just AsGoto, Just place ) ->
                                                viewLink (messages.goto place) one.text

                                            _ ->
                                                text one.text
                                    )
                                    (parts turn message)
                            )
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
                    :: (case ( isMail, messages.write, found ) of
                            ( True, Just write, _ ) ->
                                [ onClick write ]

                            ( False, _, Just place ) ->
                                [ onClick (messages.goto place) ]

                            _ ->
                                [ disabled True ]
                       )
                )
                [ text
                    (if isMail then
                        "Reply"

                     else
                        case found of
                            Just (Recording _) ->
                                "View"

                            Just (Production _) ->
                                "View"

                            _ ->
                                "Goto"
                    )
                ]
            , viewMove "Next" (can Next) (messages.move Next) (messages.move Last)
            ]
        ]


{-| Those of the players cannot be filtered.
-}
onlyFromGame : Message -> Maybe Message
onlyFromGame message =
    if message.from == Nothing then
        Just message

    else
        Nothing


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


viewLink : msg -> String -> Html msg
viewLink msg name =
    button [ type_ "button", class "link link-info inline text-left", onClick msg ] [ text name ]


glassTitle : Bool -> String
glassTitle all =
    if all then
        "Hide filtered messages"

    else
        "Show all messages"


{-| Between the messages that the player reads and those that they write.
-}
envelope : Bool -> msg -> Html msg
envelope writing press =
    button
        [ type_ "button"
        , class "btn btn-sm btn-square"
        , classList [ ( "btn-active", writing ) ]
        , title "Sending Messages to Other Players"
        , attribute "aria-label" "Sending Messages to Other Players"
        , attribute "aria-pressed"
            (if writing then
                "true"

             else
                "false"
            )
        , onClick press
        ]
        [ span [ attribute "aria-hidden" "true" ]
            [ svg [ Attributes.viewBox "0 0 20 20", Attributes.width "20", Attributes.height "20", Attributes.fill "none", Attributes.stroke "currentColor", Attributes.strokeWidth "1.6" ]
                [ Svg.path [ Attributes.d "M2.5 5 H17.5 V15 H2.5 Z M2.5 5 L10 11 L17.5 5" ] [] ]
            ]
        ]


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
