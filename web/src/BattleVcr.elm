module BattleVcr exposing (Msg(..), State, init, subscriptions, update, view)

{-| The Battle VCR of the original (VCRDlg in vcr.c): it plays a battle that the player recorded.
-}

import Array
import Battle exposing (Board, Fighter)
import Browser.Events
import Designer
import Dialog
import Format
import Html exposing (Html, button, div, p, section, span, text)
import Html.Attributes exposing (attribute, class, classList, disabled, title, type_)
import Html.Events exposing (on, onClick)
import Json.Decode as Decode exposing (Decoder)
import Picture
import Strategies
import Svg exposing (Svg, circle, g, line, path, polygon, rect, svg)
import Svg.Attributes as Svg exposing (cx, cy, d, fill, height, points, r, stroke, strokeWidth, transform, viewBox, width, x, x1, x2, y, y1, y2)
import Turn exposing (Battle, Deflected(..), Design, Relation(..), ShipClass(..), Square, Tactic(..), Token, Turn)
import Volley exposing (Bang(..), Spot)


{-| `square` and `token` are what the player looks at: the one that acts, at each phase. `speed` goes from 1 to 5.
`elapsed` is the time since this phase is on the screen, in ms, and `flies` is false when its torpedoes do not fly:
only when the battle goes on do they. `showsDesign` is for the design of the token.
-}
type alias State =
    { battle : Battle
    , board : Board
    , square : Maybe Square
    , token : Maybe Int
    , showsDesign : Bool
    , playing : Bool
    , speed : Int
    , elapsed : Float
    , flies : Bool
    }


type Msg
    = Begin
    | Back Int
    | PlayOrPause
    | Forward Int
    | End
    | SetSpeed Int
    | LookAt Square
    | LookAtToken Int
    | ShowDesign Bool
    | Elapsed Float


init : Int -> Battle -> State
init speed battle =
    { battle = battle, board = Battle.at battle 0, square = Nothing, token = Nothing, showsDesign = False, playing = False, speed = speed, elapsed = 0, flies = False }
        |> follow


{-| Looks at the token that acts, or at the first one before anyone does.
-}
follow : State -> State
follow state =
    let
        token =
            state.board.action |> Maybe.map .token |> Maybe.withDefault 0

        square =
            Battle.fighter token state.board |> Maybe.andThen .square
    in
    { state | token = square |> Maybe.map (always token), square = square }


update : Msg -> State -> State
update msg state =
    let
        stopped =
            { state | playing = False }
    in
    case msg of
        Begin ->
            goTo 0 stopped

        Back phases ->
            goTo (state.board.phase - phases) stopped

        PlayOrPause ->
            if state.playing || isOver state then
                stopped

            else
                step { state | playing = True }

        Forward 1 ->
            step stopped

        Forward phases ->
            goTo (state.board.phase + phases) stopped

        End ->
            goTo (List.length state.battle.phases) stopped

        SetSpeed speed ->
            { state | speed = clamp 1 5 speed }

        LookAt square ->
            { state | square = Just square, token = nextOn square state }

        LookAtToken token ->
            { state | token = Just token }

        ShowDesign shows ->
            { state | showsDesign = shows }

        Elapsed time ->
            let
                elapsed =
                    state.elapsed + time
            in
            if state.playing && elapsed >= flight state + Volley.pause state.speed then
                step state

            else
                { state | elapsed = elapsed, playing = state.playing && not (isOver state) }


isOver : State -> Bool
isOver { board } =
    List.isEmpty board.next


goTo : Int -> State -> State
goTo phase state =
    follow { state | board = Battle.at state.battle phase, elapsed = 0, flies = False }


step : State -> State
step state =
    if isOver state then
        { state | playing = False }

    else
        follow { state | board = Battle.forward state.board, elapsed = 0, flies = True }


{-| A click on the same square goes over its tokens.
-}
nextOn : Square -> State -> Maybe Int
nextOn square state =
    let
        tokens =
            Battle.onSquare square state.board |> List.map Tuple.first

        after =
            if state.square == Just square then
                Maybe.withDefault -1 state.token

            else
                -1
    in
    case List.filter (\token -> token > after) tokens of
        next :: _ ->
            Just next

        [] ->
            List.head tokens


flight : State -> Float
flight state =
    if state.flies then
        Volley.flight state.speed (aims state.board)

    else
        0


aims : Board -> List Volley.Aim
aims board =
    let
        squareOf token =
            Battle.fighter token board |> Maybe.andThen .square
    in
    case board.action |> Maybe.andThen (\{ token, attack } -> Maybe.map2 Tuple.pair (squareOf token) attack) of
        Just ( from, { shots } ) ->
            List.filterMap (\shot -> squareOf shot.token |> Maybe.map (\to -> { from = from, to = to, shot = shot })) shots

        Nothing ->
            []


subscriptions : State -> Sub Msg
subscriptions state =
    Sub.batch
        [ if state.playing || state.elapsed < flight state then
            Browser.Events.onAnimationFrameDelta Elapsed

          else
            Sub.none
        , Browser.Events.onKeyDown key
        ]


{-| The keys of craig-stars. Space presses the button that has the focus, if any.
-}
key : Decoder Msg
key =
    Decode.map3 (\name tag phases -> ( name, tag, phases ))
        (Decode.field "key" Decode.string)
        (Decode.at [ "target", "tagName" ] Decode.string)
        many
        |> Decode.andThen
            (\( name, tag, phases ) ->
                case ( name, tag == "BUTTON" ) of
                    ( "ArrowLeft", _ ) ->
                        Decode.succeed (Back phases)

                    ( "ArrowRight", _ ) ->
                        Decode.succeed (Forward phases)

                    ( "Home", _ ) ->
                        Decode.succeed Begin

                    ( "End", _ ) ->
                        Decode.succeed End

                    ( " ", False ) ->
                        Decode.succeed PlayOrPause

                    _ ->
                        Decode.fail "another key"
            )


{-| How many phases at once, as in the original.
-}
many : Decoder Int
many =
    Decode.map2
        (\control shift ->
            if control then
                100

            else if shift then
                10

            else
                1
        )
        (Decode.field "ctrlKey" Decode.bool)
        (Decode.field "shiftKey" Decode.bool)



-- VIEW


view : { change : Msg -> msg, close : msg } -> Turn -> State -> Html msg
view { change, close } turn state =
    Dialog.view { title = "Battle VCR", cancel = close }
        [ div [ class "flex flex-col gap-4 md:flex-row" ]
            [ div [ class "grow flex flex-col gap-3 items-center" ]
                [ div [ class "relative aspect-square w-full max-w-[calc(100dvh-9rem)]" ]
                    [ Html.map change (viewSquares turn state)
                    , viewVolley state
                    ]
                , div [ class "flex flex-wrap gap-2 justify-center" ]
                    (viewButtons state
                        |> List.map (Html.map change)
                        |> (\buttons -> buttons ++ [ button [ type_ "button", class "btn btn-sm btn-primary", onClick close ] [ text "Done" ] ])
                    )
                ]
            , div [ class "md:relative md:w-56 shrink-0" ]
                [ -- As high as the board, or the dialog moves when the text changes
                  div [ class "md:absolute md:inset-0 md:overflow-y-auto flex flex-col gap-4 text-sm" ]
                    [ Html.map change (viewPhase turn state)
                    , Html.map change (viewSelection turn state)
                    ]
                ]
            ]
        , if state.showsDesign then
            state.token
                |> Maybe.andThen (\token -> Battle.fighter token state.board)
                |> Maybe.andThen (\{ token } -> designOf turn token |> Maybe.map (Designer.viewSheet turn token.starbase))
                |> Maybe.withDefault (text "")

          else
            text ""
        ]


viewButtons : State -> List (Html Msg)
viewButtons state =
    let
        press name sign possible action =
            button
                [ type_ "button"
                , class "btn btn-sm btn-secondary font-mono"
                , title name
                , attribute "aria-label" name
                , if possible then
                    on "click" action

                  else
                    disabled True
                ]
                [ text sign ]

        started =
            state.board.phase > 0

        goesOn =
            not (isOver state)
    in
    [ press "begin" "|<<" started (Decode.succeed Begin)
    , press "previous" "<" started (Decode.map Back many)
    , press
        (if state.playing then
            "pause"

         else
            "play"
        )
        ">/||"
        (goesOn || state.playing)
        (Decode.succeed PlayOrPause)
    , press "next" ">" goesOn (Decode.map Forward many)
    , press "end" ">>|" goesOn (Decode.succeed End)
    ]


side : Int
side =
    10


viewSquares : Turn -> State -> Html Msg
viewSquares turn state =
    List.range 0 (side * side - 1)
        |> List.map (\place -> viewSquare turn state { x = modBy side place, y = place // side })
        |> div [ class "grid grid-cols-10 gap-px size-full bg-base-content/40 border border-base-content/40", attribute "role" "group", attribute "aria-label" "Battle VCR" ]


viewSquare : Turn -> State -> Square -> Html Msg
viewSquare turn state square =
    let
        there =
            Battle.onSquare square state.board

        shown =
            case List.filter (\( token, _ ) -> Just token == state.token) there of
                [] ->
                    List.head there

                looked ->
                    List.head looked

        corner place count =
            if count > 1 then
                span [ class "absolute top-0 px-0.5 bg-black/60 text-[0.6rem] leading-none pt-0.5", class place, attribute "aria-hidden" "true" ] [ text (String.fromInt count) ]

            else
                text ""

        isLooked =
            state.square == Just square
    in
    button
        [ type_ "button"
        , class "relative bg-black min-w-0 min-h-0 cursor-pointer"
        , classList [ ( "outline-2 -outline-offset-2 outline-primary", isLooked ) ]
        , attribute "aria-label" (String.join ", " (squareName square :: List.map (Tuple.second >> tokenName turn) there))
        , attribute "aria-pressed"
            (if isLooked then
                "true"

             else
                "false"
            )
        , onClick (LookAt square)
        ]
        [ shown |> Maybe.map (\( _, { token } ) -> viewShips turn token) |> Maybe.withDefault (text "")
        , corner "left-0" (List.length there)
        , corner "right-0" (there |> List.map (Tuple.second >> count_) |> List.sum)
        ]


{-| How many ships the token had at the beginning of the phase.
-}
count_ : Fighter -> Int
count_ { state, lost } =
    state.ships + lost


squareName : Square -> String
squareName { x, y } =
    "(" ++ String.fromInt x ++ ", " ++ String.fromInt y ++ ")"


{-| As in the menu of a square of the original.
-}
tokenName : Turn -> Fighter -> String
tokenName turn one =
    Turn.playerName turn one.token.owner ++ " " ++ one.token.name ++ " * " ++ String.fromInt (count_ one) ++ losses one


losses : Fighter -> String
losses { lost } =
    if lost > 0 then
        " (-" ++ String.fromInt lost ++ ")"

    else
        ""


designName : Fighter -> String
designName one =
    if count_ one > 1 then
        one.token.name ++ " * " ++ String.fromInt (count_ one)

    else
        one.token.name


thePlayer : Turn -> String -> Int -> String
thePlayer turn the id =
    let
        name =
            Turn.playerName turn id
    in
    if List.any (\player -> player.id == id && player.name /= "") turn.players then
        the ++ " " ++ name

    else
        name


viewPhase : Turn -> State -> Html Msg
viewPhase turn { battle, board, speed } =
    let
        round =
            board.action |> Maybe.map .round |> Maybe.withDefault 1

        of_ name now all =
            name ++ " " ++ String.fromInt now ++ " of " ++ String.fromInt all

        arrow name sign wanted =
            button [ type_ "button", class "btn btn-xs btn-square btn-secondary", attribute "aria-label" name, title name, onClick (SetSpeed wanted), disabled (wanted < 1 || wanted > 5) ] [ text sign ]
    in
    section [ class "md:min-h-52", attribute "aria-label" "Phase" ]
        (div [ class "flex gap-4" ]
            [ p [] [ text (of_ "Phase" (board.phase + 1) (List.length battle.phases + 1)) ]
            , p [] [ text (of_ "Round" round (Battle.rounds battle)) ]
            ]
            :: div [ class "flex items-center gap-1 mb-2" ]
                [ text ("Playback Speed: " ++ String.fromInt speed), arrow "Slower" "−" (speed - 1), arrow "Faster" "+" (speed + 1) ]
            :: (case board.action |> Maybe.andThen (\action -> Battle.fighter action.token board |> Maybe.map (Tuple.pair action)) of
                    Just ( action, actor ) ->
                        p [] [ text (thePlayer turn "The" actor.token.owner) ]
                            :: p [ class "text-info" ] [ text (designName actor) ]
                            :: (action.attack |> Maybe.map (viewAttack turn board) |> Maybe.withDefault [])

                    Nothing ->
                        []
               )
        )


viewAttack : Turn -> Board -> Turn.Attack -> List (Html Msg)
viewAttack turn board attack =
    case Battle.fighter attack.target board of
        Just target ->
            let
                { shields, armor, killed, deflected } =
                    attack

                say words =
                    p [] [ text words ]

                when condition words =
                    if condition then
                        say words

                    else
                        text ""
            in
            [ say ("attacks " ++ thePlayer turn "the" target.token.owner)
            , p [ classList [ ( "text-error", target.state.damaged > 0 || target.state.ships == 0 ) ] ] [ text (designName target) ]
            , say ("at " ++ (target.square |> Maybe.map squareName |> Maybe.withDefault "") ++ ", doing")
            , when (shields > 0)
                (String.fromInt shields
                    ++ " damage to shields"
                    ++ (if armor > 0 then
                            " and"

                        else if killed > 0 then
                            ","

                        else
                            "."
                       )
                )
            , when (armor > 0)
                (String.fromInt armor
                    ++ " damage to armor"
                    ++ (if killed > 0 then
                            ","

                        else
                            "."
                       )
                )
            , when (shields == 0 && armor == 0) "no damage."
            , when (killed > 0)
                ("destroying "
                    ++ String.fromInt killed
                    ++ (if killed == 1 then
                            " ship."

                        else
                            " ships."
                       )
                )
            , case deflected of
                NoneDeflected ->
                    text ""

                SomeDeflected ->
                    p [ class "text-error" ] [ text "(some torpedoes deflected)" ]

                AllDeflected ->
                    p [ class "text-error" ] [ text "(all torpedoes deflected)" ]
            ]

        Nothing ->
            []


viewSelection : Turn -> State -> Html Msg
viewSelection turn state =
    case state.square of
        Just square ->
            let
                there =
                    Battle.onSquare square state.board
            in
            section [ attribute "aria-label" "Selection" ]
                (p [] [ text ("Selection: " ++ squareName square) ]
                    :: (state.token
                            |> Maybe.andThen (\token -> Battle.fighter token state.board)
                            |> Maybe.map (viewFighter turn state.showsDesign)
                            |> Maybe.withDefault []
                       )
                    ++ (if List.length there > 1 then
                            [ div [ class "flex flex-col mt-2" ]
                                (List.map
                                    (\( token, one ) ->
                                        button
                                            [ type_ "button"
                                            , class "btn btn-xs btn-ghost justify-start"
                                            , classList [ ( "btn-active", Just token == state.token ) ]
                                            , onClick (LookAtToken token)
                                            ]
                                            [ text (tokenName turn one) ]
                                    )
                                    there
                                )
                            ]

                        else
                            []
                       )
                )

        Nothing ->
            text ""


viewFighter : Turn -> Bool -> Fighter -> List (Html Msg)
viewFighter turn showsDesign ({ token, state } as one) =
    let
        say words =
            p [] [ text words ]

        amount name value =
            name
                ++ ": "
                ++ (if value > 0 then
                        String.fromInt value

                    else
                        "(none)"
                   )
    in
    [ p [ class "flex items-center gap-1" ]
        [ span [ class "size-2", attribute "style" ("background:" ++ colorOf turn token.owner), attribute "aria-hidden" "true" ] []
        , text (thePlayer turn "The" token.owner)
        ]
    , p [ class "text-info" ] [ text (designName one ++ losses one) ]
    ]
        ++ (if state.ships > 0 then
                [ div [ class "grid grid-cols-2" ]
                    [ say ("Initiative: " ++ String.fromInt token.initiative)
                    , say ("Movement: " ++ Format.moves token.moves)
                    , say ("Armor: " ++ String.fromInt state.armor)
                    , if state.damaged > 0 then
                        p [ class "text-error" ]
                            [ text
                                ("Damage: "
                                    ++ (if token.starbase then
                                            ""

                                        else
                                            String.fromInt state.damaged ++ "@"
                                       )
                                    ++ String.fromInt state.damage
                                    ++ "%"
                                )
                            ]

                      else
                        say "Damage: (none)"
                    , say (amount "Shields" state.shields)
                    ]
                , if token.jamming > 0 then
                    say ("Jamming: " ++ String.fromInt token.jamming ++ "%")

                  else
                    text ""
                , if token.starbase then
                    text ""

                  else
                    say
                        ("Tactic: "
                            ++ Strategies.nameOf Strategies.tactics one.tactic
                            ++ (if one.tactic == Disengage then
                                    " in " ++ String.fromInt one.toLeave ++ " moves."

                                else
                                    ""
                               )
                        )
                , say ("Primary Target: " ++ Strategies.nameOf Strategies.preys token.primary)
                , say ("Secondary Target: " ++ Strategies.nameOf Strategies.preys token.secondary)
                ]

            else
                [ say "<Dead>" ]
           )
        ++ (case designOf turn token of
                Just _ ->
                    [ button
                        [ type_ "button"
                        , class "btn btn-xs btn-square btn-secondary mt-1"
                        , classList [ ( "btn-active", showsDesign ) ]
                        , title "Ship Design"
                        , attribute "aria-label" "Ship Design"
                        , attribute "aria-pressed"
                            (if showsDesign then
                                "true"

                             else
                                "false"
                            )
                        , onClick (ShowDesign (not showsDesign))
                        ]
                        [ text "?" ]
                    ]

                Nothing ->
                    []
           )


{-| Nothing when it is not there anymore this year.
-}
designOf : Turn -> Token -> Maybe Design
designOf turn token =
    (if token.owner /= turn.player then
        turn.otherDesigns

     else if token.starbase then
        turn.starbaseDesigns

     else
        turn.designs
    )
        |> List.filter (\design -> design.owner == token.owner && design.id == token.design && design.hull == token.hull)
        |> List.head



-- DRAWINGS


{-| As on the map.
-}
colorOf : Turn -> Int -> String
colorOf turn owner =
    case Turn.relation turn owner of
        Self ->
            "#7a7aff"

        Friend ->
            "#ffff00"

        _ ->
            "#ff4040"


{-| The square in the color of the owner is instead of the emblem of their race.
-}
viewShips : Turn -> Token -> Html msg
viewShips turn token =
    let
        color =
            colorOf turn token.owner
    in
    case Picture.hull token.hull (designOf turn token |> Maybe.map .picture |> Maybe.withDefault 0) of
        Just picture ->
            span []
                [ Picture.view "absolute inset-0 size-full p-[4%]" picture
                , span [ class "absolute bottom-0.5 left-0.5 size-1.5", attribute "style" ("background:" ++ color) ] []
                ]

        Nothing ->
            drawing color token


{-| A shape for each class of ships, without a picture of the hull.
-}
drawing : String -> Token -> Html msg
drawing color token =
    let
        shape =
            polygon [ points (outline token), fill color, stroke "#000000", strokeWidth "1" ] []
    in
    svg [ viewBox "0 0 64 64", Svg.class "absolute inset-0 size-full p-[8%]", attribute "aria-hidden" "true" ]
        (if token.starbase then
            [ circle [ cx "32", cy "32", r "22", fill "none", stroke color, strokeWidth "6" ] []
            , circle [ cx "32", cy "32", r "9", fill color ] []
            , path [ d "M32 2v14M32 48v14M2 32h14M48 32h14", stroke color, strokeWidth "5" ] []
            ]

         else if token.class == Just FuelTransport then
            [ rect [ x "14", y "14", width "14", height "44", Svg.rx "7", fill color ] []
            , rect [ x "36", y "14", width "14", height "44", Svg.rx "7", fill color ] []
            , polygon [ points "32,2 40,18 24,18", fill color ] []
            ]

         else
            [ shape ]
        )


outline : Token -> String
outline { class } =
    case class of
        Just Scout ->
            "32,2 46,58 32,48 18,58"

        Just Warship ->
            "32,2 40,22 58,46 58,58 38,50 32,60 26,50 6,58 6,46 24,22"

        Just Bomber ->
            "32,10 62,48 46,46 32,54 18,46 2,48"

        Just Freighter ->
            "32,4 44,14 44,58 20,58 20,14"

        Just Colony ->
            "32,4 46,24 40,34 50,46 50,58 14,58 14,46 24,34 18,24"

        Just Miner ->
            "32,6 54,20 54,46 32,58 10,46 10,20"

        Just Utility ->
            "32,4 56,32 32,60 8,32"

        _ ->
            "32,4 52,58 32,46 12,58"


viewVolley : State -> Html msg
viewVolley state =
    let
        time =
            if state.flies then
                state.elapsed

            else
                -- All that there is to see
                flightOfAll + 1

        flightOfAll =
            Volley.flight state.speed (aims state.board)

        { lines, bangs, torpedo } =
            Volley.frame state.speed time (aims state.board)

        board =
            String.fromFloat (toFloat side * Volley.cell)
    in
    svg [ viewBox ("0 0 " ++ board ++ " " ++ board), Svg.class "absolute inset-0 size-full pointer-events-none", attribute "aria-hidden" "true" ]
        (List.map viewLine lines
            ++ List.map (\( bang, spot ) -> placed spot [ viewBang bang ]) bangs
            ++ (torpedo |> Maybe.map (\( image, spot ) -> [ g [ Svg.class "motion-reduce:hidden" ] [ placed spot [ viewTorpedo image ] ] ]) |> Maybe.withDefault [])
        )


placed : Spot -> List (Svg msg) -> Svg msg
placed spot =
    g [ transform ("translate(" ++ String.fromFloat spot.x ++ " " ++ String.fromFloat spot.y ++ ")") ]


viewLine : Volley.Line -> Svg msg
viewLine { from, to, strong } =
    line
        [ x1 (String.fromFloat from.x)
        , y1 (String.fromFloat from.y)
        , x2 (String.fromFloat to.x)
        , y2 (String.fromFloat to.y)
        , strokeWidth "1.5"
        , stroke
            (if strong then
                "#6c8cff"

             else
                "#ff0000"
            )
        ]
        []


{-| A star with eight points.
-}
viewBang : Bang -> Svg msg
viewBang bang =
    let
        size =
            case bang of
                Small ->
                    8

                Medium ->
                    11.5

                Big ->
                    15

        radius place =
            if modBy 2 place == 1 then
                size * 0.38

            else if modBy 4 place == 0 then
                size

            else
                size * 0.69

        corner place =
            let
                ( left, top ) =
                    fromPolar ( radius place, degrees (22.5 * toFloat place) )
            in
            String.fromFloat left ++ "," ++ String.fromFloat top
    in
    polygon [ points (List.range 0 15 |> List.map corner |> String.join " "), fill "#ff0000", stroke "#800000", strokeWidth "1" ] []


{-| It blinks.
-}
viewTorpedo : Int -> Svg msg
viewTorpedo image =
    if modBy 2 image == 0 then
        polygon [ points "0,-6.5 1.8,-1.8 6.5,0 1.8,1.8 0,6.5 -1.8,1.8 -6.5,0 -1.8,-1.8", fill "#ff0000", stroke "#800000", strokeWidth "0.5" ] []

    else
        circle [ r "2", fill "#ffff00" ] []
