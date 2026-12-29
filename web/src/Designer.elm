module Designer exposing (Msg(..), Over(..), Shown(..), State, accepted, figured, init, newName, sketch, subscriptions, update, view, viewSheet)

{-| The ship and starbase designer (SlotDlg in buildui.c of the original).

The player drags the parts to the slots with the mouse, as in the original, or puts them there with two clicks, in any order:
these work on a phone too.

-}

import Browser.Events
import Dialog
import Dict
import Format exposing (number)
import Html exposing (Html, button, div, fieldset, h2, input, label, legend, li, option, p, select, span, text, ul)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, maxlength, name, selected, style, title, type_, value)
import Html.Events exposing (on, onCheck, onClick, onInput, preventDefaultOn)
import Json.Decode as Decode exposing (Decoder)
import Order exposing (Order)
import Pane
import Picture
import Technologies
import Turn exposing (Blueprint, Design, Fitting, Hull, Slot, Technology, Turn)


{-| `chosen` is what the player looks at in the list of `shown`, Nothing for the first one. `figures` are those of the last
sketch, and `said` is what the game answers to something impossible.
-}
type alias State =
    { starbases : Bool
    , shown : Shown
    , chosen : Maybe String
    , category : Maybe String
    , editing : Maybe Editing
    , figures : Maybe Design
    , said : Maybe String
    }


type Shown
    = Existing
    | Hulls
    | Others
    | Components


{-| `number` is Nothing for a new design. `part` waits for a click on a slot, and `slot` for a click on a part. `last` is
the slot of the last part that was dragged: the page tells what it has, and nothing waits. `dropped` is True just after a
drag: when it ends where it began, the browser makes a click of it too, that the player did not want.
-}
type alias Editing =
    { number : Maybe Int
    , plan : Blueprint
    , part : Maybe String
    , slot : Maybe Int
    , category : Maybe String
    , drag : Maybe Drag
    , last : Maybe Int
    , dropped : Bool
    }


{-| A part under the mouse, from the list or from a slot. Until the mouse moves away, it can be a click.
-}
type alias Drag =
    { part : String
    , from : Maybe Int
    , count : Int
    , start : ( Float, Float )
    , now : ( Float, Float )
    , over : Over
    , moves : Bool
    }


type Over
    = OverSlot Int
    | OverParts
    | Elsewhere


init : State
init =
    { starbases = False, shown = Existing, chosen = Nothing, category = Nothing, editing = Nothing, figures = Nothing, said = Nothing }


type Msg
    = ShowStarbases Bool
    | Show Shown
    | Choose String
    | ChooseCategory String
    | Copy
    | Edit
    | Cancel
    | SetName String
    | SetPicture Int
    | ClickPart String
    | ClickSlot Int { shift : Bool, ctrl : Bool }
    | Put Int Int
    | Press { part : String, from : Maybe Int, count : Int } ( Float, Float )
    | Move { pressed : Bool } Over ( Float, Float )
    | Release Over
    | Dropped
    | StopNativeDrag


{-| What the engine must calculate for the page, Nothing when the turn has it already.
-}
sketch : Turn -> State -> Maybe Blueprint
sketch turn state =
    case state.editing of
        Just { plan } ->
            Just plan

        Nothing ->
            if state.shown == Hulls then
                current turn state |> Maybe.andThen (planOf turn)

            else
                Nothing


figured : Design -> State -> State
figured design state =
    { state | figures = Just design }


{-| Once the order is given: the page shows the design again.
-}
accepted : Order -> State -> State
accepted order state =
    let
        done =
            { state | editing = Nothing, shown = Existing, said = Nothing }
    in
    case order of
        Order.ChangeDesign { id } ->
            { done | starbases = id.starbase, chosen = Just (String.fromInt id.number) }

        _ ->
            { done | chosen = Nothing }



-- WHAT THE TURN HAS


{-| Something that the player can look at. The key is unique in its list.
-}
type Item
    = OfPlayer Design
    | OfOther Design
    | Bare Technology


key : Item -> String
key item =
    case item of
        OfPlayer design ->
            String.fromInt design.id

        OfOther design ->
            String.fromInt design.owner ++ "/" ++ String.fromInt design.id

        Bare technology ->
            technology.name


technologyNamed : Turn -> String -> Maybe Technology
technologyNamed turn wanted =
    turn.technologies |> List.filter (\one -> one.name == wanted) |> List.head


hullNamed : Turn -> String -> Maybe Hull
hullNamed turn =
    technologyNamed turn >> Maybe.andThen .hull


isAvailable : Technology -> Bool
isAvailable technology =
    technology.research == Just 0


ownDesigns : Turn -> Bool -> List Design
ownDesigns turn starbases =
    if starbases then
        turn.starbaseDesigns

    else
        turn.designs


items : Turn -> State -> List Item
items turn { starbases, shown } =
    let
        sameKind =
            Maybe.map .starbase >> (==) (Just starbases)
    in
    case shown of
        Existing ->
            List.map OfPlayer (ownDesigns turn starbases)

        Hulls ->
            turn.technologies |> List.filter (\one -> isAvailable one && sameKind one.hull) |> List.map Bare

        Others ->
            turn.otherDesigns |> List.filter (.hull >> hullNamed turn >> sameKind) |> List.map OfOther

        Components ->
            []


current : Turn -> State -> Maybe Item
current turn state =
    let
        list =
            items turn state
    in
    case List.filter (\item -> Just (key item) == state.chosen) list of
        found :: _ ->
            Just found

        [] ->
            List.head list


{-| The copy of a design, without what the player cannot build.
-}
planOf : Turn -> Item -> Maybe Blueprint
planOf turn item =
    let
        emptied hull =
            List.map (\_ -> { part = "", count = 0 }) hull.slots

        known hull part =
            if part.count > 0 && (technologyNamed turn part.part |> Maybe.map isAvailable |> Maybe.withDefault False) && not (Dict.member part.part hull.refuses) then
                part

            else
                { part = "", count = 0 }

        copy name design hull =
            { name = name
            , hull = design.hull
            , picture = design.picture
            , slots = design.slots |> Maybe.map (List.map (known hull)) |> Maybe.withDefault (emptied hull)
            }
    in
    case item of
        OfPlayer design ->
            hullNamed turn design.hull
                |> Maybe.map
                    (copy
                        (if design.received then
                            design.name

                         else
                            newName design.name
                        )
                        design
                    )

        OfOther design ->
            hullNamed turn design.hull |> Maybe.map (copy design.name design)

        Bare technology ->
            technology.hull |> Maybe.map (\hull -> { name = technology.name, hull = technology.name, picture = 0, slots = emptied hull })


{-| MakeNewName of the original: "Scout", "Scout (2)", "Scout (3)"...
-}
newName : String -> String
newName old =
    let
        digit =
            old |> String.dropRight 1 |> String.right 1 |> String.toInt
    in
    if String.length old > 27 then
        old

    else
        case ( String.endsWith ")" old && String.right 1 (String.dropRight 2 old) == "(", digit ) of
            ( True, Just count ) ->
                String.dropRight 2 old ++ String.fromInt (modBy 10 (count + 1)) ++ ")"

            _ ->
                old ++ " (2)"


{-| The first number that no design has.
-}
freeNumber : Turn -> Bool -> Maybe Int
freeNumber turn starbases =
    let
        most =
            if starbases then
                turn.designRules.starbases

            else
                turn.designRules.ships

        used =
            List.map .id (ownDesigns turn starbases)
    in
    List.range 0 (most - 1) |> List.filter (\id -> not (List.member id used)) |> List.head



-- UPDATE


update : Turn -> Msg -> State -> State
update turn msg state =
    case msg of
        ShowStarbases starbases ->
            { state | starbases = starbases, chosen = Nothing, category = Nothing, said = Nothing }

        Show shown ->
            { state | shown = shown, chosen = Nothing, said = Nothing }

        Choose chosen ->
            { state | chosen = Just chosen, said = Nothing }

        ChooseCategory category ->
            let
                wanted =
                    if category == "" then
                        Nothing

                    else
                        Just category
            in
            case state.editing of
                Just editing ->
                    { state | editing = Just { editing | category = wanted } }

                Nothing ->
                    { state | category = wanted, chosen = Nothing }

        Copy ->
            case current turn state of
                Just item ->
                    let
                        hull =
                            case item of
                                OfPlayer design ->
                                    if design.received then
                                        design.hull

                                    else
                                        ""

                                OfOther design ->
                                    design.hull

                                Bare _ ->
                                    ""
                    in
                    if hull == "" || (technologyNamed turn hull |> Maybe.map isAvailable |> Maybe.withDefault False) then
                        { state | editing = planOf turn item |> Maybe.map (edit Nothing), said = Nothing }

                    else
                        { state | said = Just "You can't copy this ship design because you can't build the hull it's based on." }

                Nothing ->
                    state

        Edit ->
            case current turn state of
                Just ((OfPlayer design) as item) ->
                    { state
                        | editing = planOf turn item |> Maybe.map (\plan -> edit (Just design.id) { plan | name = design.name })
                        , said = Nothing
                    }

                _ ->
                    state

        Cancel ->
            { state | editing = Nothing, said = Nothing }

        _ ->
            case state.editing |> Maybe.andThen (\editing -> hullNamed turn editing.plan.hull |> Maybe.map (Tuple.pair editing)) of
                Just ( editing, hull ) ->
                    change turn hull msg editing { state | said = Nothing }

                Nothing ->
                    state


edit : Maybe Int -> Blueprint -> Editing
edit id plan =
    { number = id, plan = plan, part = Nothing, slot = Nothing, category = Nothing, drag = Nothing, last = Nothing, dropped = False }


change : Turn -> Hull -> Msg -> Editing -> State -> State
change turn hull msg editing state =
    case ( msg, editing.dropped ) of
        ( Dropped, _ ) ->
            { state | editing = Just { editing | dropped = False } }

        ( ClickPart _, True ) ->
            state

        ( ClickSlot _ _, True ) ->
            state

        _ ->
            changeDesign turn hull msg editing state


changeDesign : Turn -> Hull -> Msg -> Editing -> State -> State
changeDesign turn hull msg ({ plan } as editing) state =
    let
        edited new =
            { state | editing = Just new }

        slotAt index =
            hull.slots |> List.drop index |> List.head

        fittingAt index =
            plan.slots |> List.drop index |> List.head |> Maybe.withDefault { part = "", count = 0 }

        fits part index =
            case ( slotAt index, technologyNamed turn part ) of
                ( Just slot, Just technology ) ->
                    accepts hull slot technology

                _ ->
                    False

        put index part count =
            { plan | slots = List.indexedMap (setSlot index part count) plan.slots }

        setSlot index part count at old =
            case ( at == index, slotAt index ) of
                ( True, Just slot ) ->
                    let
                        -- A ship needs all its engines
                        all =
                            if slot.required && count > 0 then
                                slot.count

                            else
                                clamp 0 slot.count count
                    in
                    if all == 0 then
                        { part = "", count = 0 }

                    else
                        { part = part, count = all }

                _ ->
                    old
    in
    case msg of
        SetName new ->
            edited { editing | plan = { plan | name = new } }

        SetPicture new ->
            edited { editing | plan = { plan | picture = new } }

        ClickPart part ->
            case ( Dict.get part hull.refuses, editing.slot ) of
                ( Just why, _ ) ->
                    { state | said = Just why }

                ( Nothing, Just index ) ->
                    if editing.part == Nothing && fits part index then
                        edited { editing | plan = put index part (slotAt index |> Maybe.map .count |> Maybe.withDefault 0) }

                    else
                        edited { editing | part = Just part, slot = Nothing }

                ( Nothing, Nothing ) ->
                    edited
                        { editing
                            | part =
                                if editing.part == Just part then
                                    Nothing

                                else
                                    Just part
                        }

        ClickSlot index { shift, ctrl } ->
            let
                present =
                    fittingAt index

                more =
                    if ctrl then
                        slotAt index |> Maybe.map .count |> Maybe.withDefault 0

                    else if shift then
                        4

                    else
                        1
            in
            case editing.part of
                Just part ->
                    if fits part index then
                        edited
                            { editing
                                | slot = Just index
                                , plan =
                                    put index
                                        part
                                        (if present.part == part then
                                            present.count + more

                                         else
                                            more
                                        )
                            }

                    else
                        edited { editing | part = Nothing, slot = Just index }

                Nothing ->
                    edited
                        { editing
                            | slot =
                                if editing.slot == Just index then
                                    Nothing

                                else
                                    Just index
                        }

        Put index count ->
            edited { editing | plan = put index (fittingAt index).part count }

        Press { part, from, count } place ->
            edited { editing | drag = Just { part = part, from = from, count = count, start = place, now = place, over = Elsewhere, moves = False } }

        Move { pressed } over (( x, y ) as place) ->
            case ( pressed, editing.drag ) of
                ( True, Just drag ) ->
                    let
                        ( startX, startY ) =
                            drag.start
                    in
                    edited { editing | drag = Just { drag | now = place, over = over, moves = drag.moves || abs (x - startX) + abs (y - startY) > 4 } }

                -- The button was released outside the window
                _ ->
                    edited { editing | drag = Nothing }

        Release over ->
            let
                dropped =
                    { editing | drag = Nothing, dropped = Maybe.map .moves editing.drag == Just True }
            in
            case ( editing.drag, over ) of
                ( Just drag, OverSlot index ) ->
                    let
                        present =
                            fittingAt index

                        room =
                            (slotAt index |> Maybe.map .count |> Maybe.withDefault 0) - present.count

                        added =
                            min room drag.count

                        without from slots =
                            List.indexedMap (setSlot from drag.part ((fittingAt from).count - added)) slots

                        filled =
                            put index drag.part (present.count + added)
                    in
                    if not drag.moves || drag.from == Just index then
                        edited dropped

                    else if Dict.member drag.part hull.refuses then
                        { state | editing = Just dropped, said = Dict.get drag.part hull.refuses }

                    else if not (fits drag.part index) || added <= 0 || (present.count > 0 && present.part /= drag.part) then
                        edited dropped

                    else
                        edited
                            { dropped
                                | part = Nothing
                                , slot = Nothing
                                , last = Just index
                                , plan = { filled | slots = drag.from |> Maybe.map (\from -> without from filled.slots) |> Maybe.withDefault filled.slots }
                            }

                -- Back where the parts come from
                ( Just drag, OverParts ) ->
                    case ( drag.moves, drag.from ) of
                        ( True, Just index ) ->
                            edited { dropped | last = Just index, plan = put index drag.part (removed (slotAt index) drag (fittingAt index).count) }

                        _ ->
                            edited dropped

                _ ->
                    edited dropped

        _ ->
            state


{-| What stays in a slot. The engines of a ship go together.
-}
removed : Maybe Slot -> Drag -> Int -> Int
removed slot drag count =
    if Maybe.map .required slot == Just True then
        0

    else
        count - drag.count


accepts : Hull -> Slot -> Technology -> Bool
accepts hull slot technology =
    not (Dict.member technology.name hull.refuses)
        && (technology.part |> Maybe.map (\kind -> List.member kind slot.kinds) |> Maybe.withDefault False)



-- DRAGGING


{-| While a part is under the mouse.
-}
subscriptions : State -> Sub Msg
subscriptions state =
    if Maybe.map .dropped state.editing == Just True then
        -- The click of the browser comes before
        Browser.Events.onAnimationFrame (always Dropped)

    else if (state.editing |> Maybe.andThen .drag) == Nothing then
        Sub.none

    else
        Sub.batch
            [ Browser.Events.onMouseMove
                (Decode.map3 (\buttons -> Move { pressed = buttons /= 0 })
                    (Decode.field "buttons" Decode.int)
                    (Decode.field "target" over_)
                    position
                )
            , Browser.Events.onMouseUp (Decode.map Release (Decode.field "target" over_))
            ]


position : Decoder ( Float, Float )
position =
    Decode.map2 Tuple.pair (Decode.field "clientX" Decode.float) (Decode.field "clientY" Decode.float)


{-| The slot, or the list, that has this node.
-}
over_ : Decoder Over
over_ =
    Decode.oneOf
        [ Decode.field "id" Decode.string
            |> Decode.andThen
                (\found ->
                    if found == partsId then
                        Decode.succeed OverParts

                    else if String.startsWith slotId found then
                        String.dropLeft (String.length slotId) found |> String.toInt |> Maybe.map (OverSlot >> Decode.succeed) |> Maybe.withDefault (Decode.fail "not a slot")

                    else
                        Decode.fail "not a place for a part"
                )
        , Decode.field "parentElement" (Decode.lazy (\_ -> over_))
        , Decode.succeed Elsewhere
        ]


partsId : String
partsId =
    "design-parts"


slotId : String
slotId =
    "design-slot-"


{-| The left button on a part. One of them, up to 4 with Shift, and all of them with Ctrl.
-}
onPress : { part : String, from : Maybe Int, all : Int } -> Html.Attribute Msg
onPress { part, from, all } =
    on "mousedown"
        (Decode.map4 (\_ shift ctrl -> Press { part = part, from = from, count = taken shift ctrl all })
            (Decode.field "button" Decode.int
                |> Decode.andThen
                    (\number_ ->
                        if number_ == 0 then
                            Decode.succeed ()

                        else
                            Decode.fail "another button"
                    )
            )
            (Decode.field "shiftKey" Decode.bool)
            (Decode.field "ctrlKey" Decode.bool)
            position
        )


taken : Bool -> Bool -> Int -> Int
taken shift ctrl all =
    if ctrl then
        all

    else if shift then
        min 4 all

    else
        min 1 all


{-| Or the browser drags the picture itself.
-}
noNativeDrag : msg -> Html.Attribute msg
noNativeDrag msg =
    preventDefaultOn "dragstart" (Decode.succeed ( msg, True ))


viewDragged : Turn -> Editing -> Html msg
viewDragged turn { drag } =
    case drag of
        Just { part, now, moves } ->
            if moves then
                div
                    [ class "fixed z-50 pointer-events-none -translate-x-1/2 -translate-y-1/2 opacity-80 bg-base-300 rounded p-0.5 text-xs"
                    , style "left" (String.fromFloat (Tuple.first now) ++ "px")
                    , style "top" (String.fromFloat (Tuple.second now) ++ "px")
                    ]
                    [ technologyNamed turn part |> Maybe.andThen Picture.technology |> Maybe.map (Picture.view "size-12") |> Maybe.withDefault (text part) ]

            else
                text ""

        Nothing ->
            text ""



-- VIEW


{-| `give` is Nothing when the player cannot change anything, and `ask` is a question before it.
-}
type alias Config msg =
    { change : Msg -> msg
    , show : String -> msg
    , give : Maybe (Order -> msg)
    , ask : Dialog.Question msg -> msg
    }


view : Config msg -> Turn -> State -> Html msg
view config turn state =
    div [ class "h-full overflow-auto bg-base-100 p-4" ]
        [ case ( config.give, state.editing ) of
            ( Just give, Just editing ) ->
                case hullNamed turn editing.plan.hull of
                    Just hull ->
                        viewEditor config give turn state editing hull

                    Nothing ->
                        text ""

            _ ->
                viewDesigns config turn state
        ]


viewDesigns : Config msg -> Turn -> State -> Html msg
viewDesigns config turn state =
    div [ class "grid gap-6 md:grid-cols-[13rem_minmax(0,1fr)] max-w-5xl" ]
        [ div [ class "flex flex-col gap-4 max-md:grid max-md:grid-cols-2" ]
            [ choices "Design"
                [ ( "Ships", not state.starbases, ShowStarbases False )
                , ( "Starbases", state.starbases, ShowStarbases True )
                ]
                |> Html.map config.change
            , choices "View"
                [ ( "Existing Designs", state.shown == Existing, Show Existing )
                , ( "Available Hull Types", state.shown == Hulls, Show Hulls )
                , ( "Enemy Hulls", state.shown == Others, Show Others )
                , ( "Components", state.shown == Components, Show Components )
                ]
                |> Html.map config.change
            , case ( config.give, state.shown ) of
                ( _, Components ) ->
                    text ""

                ( Just give, _ ) ->
                    viewButtons config give turn state (current turn state)

                ( Nothing, _ ) ->
                    text ""
            ]
        , if state.shown == Components then
            viewComponents config turn state

          else
            viewItem config turn state
        ]


choices : String -> List ( String, Bool, msg ) -> Html msg
choices title_ list =
    fieldset [ class "flex flex-col gap-1" ]
        (legend [ class "font-bold" ] [ text title_ ]
            :: List.map
                (\( text_, isChosen, msg ) ->
                    label [ class "flex gap-2 items-center cursor-pointer" ]
                        [ input [ type_ "radio", name title_, class "radio radio-sm", checked isChosen, onCheck (\_ -> msg) ] [], text text_ ]
                )
                list
        )


viewButtons : Config msg -> (Order -> msg) -> Turn -> State -> Maybe Item -> Html msg
viewButtons config give turn state item =
    let
        action text_ msg =
            button [ type_ "button", class "btn btn-sm", msg |> Maybe.map onClick |> Maybe.withDefault (disabled True) ] [ text text_ ]

        own =
            case item of
                Just (OfPlayer design) ->
                    if design.permanent then
                        Nothing

                    else
                        Just design

                _ ->
                    Nothing

        asked { deleting, queued } design msg =
            case warning { starbase = state.starbases, deleting = deleting } design queued of
                Just question ->
                    config.ask
                        { title =
                            if deleting then
                                "Delete Design"

                            else
                                "Edit Design"
                        , question = question
                        , yes = msg
                        }

                Nothing ->
                    msg
    in
    div [ class "flex flex-col gap-2 max-md:col-span-2 max-md:flex-row max-md:flex-wrap" ]
        [ action "Copy Selected Design"
            (if item == Nothing || freeNumber turn state.starbases == Nothing then
                Nothing

             else
                Just (config.change Copy)
            )
        , action "Delete Selected Design"
            (own
                |> Maybe.map
                    (\design ->
                        give (Order.DeleteDesign { starbase = state.starbases, number = design.id })
                            |> asked { deleting = True, queued = queuedOf turn state.starbases False design.id } design
                    )
            )
        , action "Edit Selected Design"
            (own
                |> Maybe.andThen
                    (\design ->
                        if design.existing > 0 || design.received then
                            Nothing

                        else
                            Just (asked { deleting = False, queued = queuedOf turn state.starbases True design.id } design (config.change Edit))
                    )
            )
        ]


{-| How many are in the queues, and whether some have work done. A ship that changes can only be too large for a space dock.
-}
queuedOf : Turn -> Bool -> Bool -> Int -> { count : Int, started : Bool }
queuedOf turn starbase onlyInDocks id =
    let
        product =
            if starbase then
                Turn.StarbaseDesign id

            else
                Turn.ShipDesign id

        limited economy =
            economy.starbase |> Maybe.andThen .dock |> Maybe.map (\dock -> dock > 0) |> Maybe.withDefault False

        lines =
            turn.planets
                |> List.filterMap .economy
                |> List.filter (\economy -> not onlyInDocks || (not starbase && limited economy))
                |> List.concatMap .queue
                |> List.filter (\line -> line.product == product)
    in
    { count = List.sum (List.map .count lines), started = List.any (\line -> line.percent > 0) lines }


{-| Those of the original.
-}
warning : { starbase : Bool, deleting : Bool } -> Design -> { count : Int, started : Bool } -> Maybe String
warning { starbase, deleting } design queued =
    let
        many count =
            if count == 1 then
                String.fromInt count ++ " " ++ design.name

            else
                String.fromInt count ++ " " ++ design.name ++ "s"

        done =
            if queued.started then
                " with some work done"

            else
                ""

        these =
            if starbase then
                "these starbases"

            else
                "these ships"
    in
    if not deleting then
        if queued.count > 0 then
            Just ("You currently have " ++ many queued.count ++ " in production queues" ++ done ++ ". If you edit this design, some of these ships may be removed from the queues. Are you sure?")

        else
            Nothing

    else if design.existing > 0 && queued.count > 0 then
        Just
            ("You currently have "
                ++ many design.existing
                ++ " and "
                ++ String.fromInt queued.count
                ++ " in production"
                ++ done
                ++ ". If you delete this design, "
                ++ these
                ++ " will be destroyed and/or removed from the queues. Are you sure?"
            )

    else if queued.count > 0 then
        Just ("You currently have " ++ many queued.count ++ " in production queues" ++ done ++ ". If you delete this design, " ++ these ++ " will be removed from the queues. Are you sure?")

    else if design.existing > 0 then
        Just ("You currently have " ++ many design.existing ++ ". If you delete this design, " ++ these ++ " will be destroyed. Are you sure?")

    else
        Nothing


viewSaid : State -> Html msg
viewSaid { said } =
    said |> Maybe.map (\why -> p [ class "text-warning", attribute "role" "alert" ] [ text why ]) |> Maybe.withDefault (text "")


viewItem : Config msg -> Turn -> State -> Html msg
viewItem config turn state =
    let
        present =
            current turn state

        nameOf item =
            case item of
                OfPlayer design ->
                    design.name

                OfOther design ->
                    Turn.ownerName turn design.owner ++ " " ++ design.name

                Bare technology ->
                    technology.name

        choice item =
            option [ value (key item), selected (Just (key item) == Maybe.map key present) ] [ text (nameOf item) ]

        shown =
            case present of
                Just (OfPlayer design) ->
                    [ viewHull design.hull design.picture (viewSchematic turn design.hull (Maybe.withDefault [] design.slots) Nothing (Just design))
                    , p [ class "text-center", title "Existing / Built" ] [ text (number design.existing ++ " / " ++ number design.built) ]
                    , viewFigures { bare = False, name = design.name } turn state.starbases design
                    ]

                Just (OfOther design) ->
                    [ viewHull design.hull design.picture (viewSchematic turn design.hull (Maybe.withDefault [] design.slots) Nothing (Just design))
                    , viewFigures { bare = design.slots == Nothing, name = design.name } turn state.starbases design
                    ]

                Just (Bare technology) ->
                    let
                        figures =
                            figuresOf technology.name state
                    in
                    [ viewHull technology.name 0 (viewSchematic turn technology.name [] Nothing figures)
                    , figures |> Maybe.map (viewFigures { bare = True, name = technology.name } turn state.starbases) |> Maybe.withDefault (text "")
                    ]

                Nothing ->
                    []
    in
    div [ class "flex flex-col gap-3 min-w-0 max-w-xl" ]
        (select [ class "select select-sm w-full", attribute "aria-label" "Design", onInput (Choose >> config.change), disabled (present == Nothing) ]
            (List.map choice (items turn state))
            :: viewSaid state
            :: shown
        )


{-| The last ones are of the same hull until the engine answers.
-}
figuresOf : String -> State -> Maybe Design
figuresOf hull { figures } =
    case figures of
        Just design ->
            if design.hull == hull then
                figures

            else
                Nothing

        Nothing ->
            Nothing



-- EDITOR


viewEditor : Config msg -> (Order -> msg) -> Turn -> State -> Editing -> Hull -> Html msg
viewEditor config give turn state editing hull =
    let
        { plan } =
            editing

        noEngines =
            List.map2 (\slot fitting -> slot.required && fitting.count < slot.count) hull.slots plan.slots |> List.any identity

        id =
            case editing.number of
                Just present ->
                    Just present

                Nothing ->
                    freeNumber turn hull.starbase

        ok =
            if noEngines || String.isEmpty (String.trim plan.name) || bytes plan.name > turn.designRules.nameLength then
                Nothing

            else
                Maybe.map (\free -> give (Order.ChangeDesign { id = { starbase = hull.starbase, number = free }, plan = plan })) id

        figures =
            figuresOf plan.hull state
    in
    -- On a phone the parts are right under the schematic
    div [ class "grid gap-x-6 gap-y-3 md:grid-cols-[17rem_minmax(0,1fr)] md:grid-rows-[auto_1fr] max-w-5xl" ]
        [ div [ class "flex flex-col gap-3 min-w-0 max-w-xl w-full md:col-start-2" ]
            [ div [ class "flex gap-2" ]
                [ input
                    [ type_ "text"
                    , class "input input-sm grow min-w-0"
                    , attribute "aria-label" "Design"
                    , maxlength turn.designRules.nameLength
                    , value plan.name
                    , onInput (SetName >> config.change)
                    ]
                    []
                , button [ type_ "button", class "btn btn-sm btn-primary", ok |> Maybe.map onClick |> Maybe.withDefault (disabled True) ] [ text "OK" ]
                , button [ type_ "button", class "btn btn-sm", onClick (config.change Cancel) ] [ text "Cancel" ]
                ]
            , Html.map config.change (viewPictures turn plan)
            , viewSchematic turn plan.hull plan.slots (Just ( config.change, editing )) figures
            , viewSaid state
            , if noEngines then
                p [ class "text-warning" ] [ text "This ship design does not have any engines. You must add engines before the design will be accepted." ]

              else
                text ""
            ]
        , div [ class "min-w-0 md:col-start-1 md:row-start-1 md:row-span-2" ] [ viewParts config turn editing hull ]
        , div [ class "flex flex-col gap-3 min-w-0 max-w-xl w-full md:col-start-2" ]
            [ viewSelection config turn editing hull
            , figures |> Maybe.map (viewFigures { bare = False, name = plan.name } turn hull.starbase) |> Maybe.withDefault (text "")
            ]
        , viewDragged turn editing
        ]


{-| In UTF-8, like the engine counts them.
-}
bytes : String -> Int
bytes =
    let
        size char =
            if Char.toCode char < 0x80 then
                1

            else if Char.toCode char < 0x0800 then
                2

            else if Char.toCode char < 0x00010000 then
                3

            else
                4
    in
    String.foldl (\char sum -> sum + size char) 0


{-| Those that some slot accepts, or the selected one. The game does not even propose the ones that a hull refuses without
a reason.
-}
viewParts : Config msg -> Turn -> Editing -> Hull -> Html msg
viewParts config turn editing hull =
    let
        slots =
            case ( editing.part, editing.slot ) of
                ( Nothing, Just index ) ->
                    hull.slots |> List.drop index |> List.take 1

                _ ->
                    hull.slots

        accepted_ technology =
            technology.part |> Maybe.map (\kind -> List.any (.kinds >> List.member kind) slots) |> Maybe.withDefault False

        possible =
            turn.technologies |> List.filter (\one -> isAvailable one && accepted_ one && Dict.get one.name hull.refuses /= Just "")

        line technology =
            li []
                [ button
                    [ type_ "button"
                    , classList [ ( "menu-active", editing.part == Just technology.name ) ]
                    , attribute "aria-pressed"
                        (if editing.part == Just technology.name then
                            "true"

                         else
                            "false"
                        )
                    , class "select-none"
                    , onClick (config.change (ClickPart technology.name))
                    , onPress { part = technology.name, from = Nothing, all = 1000 } |> Html.Attributes.map config.change
                    , noNativeDrag (config.change StopNativeDrag)
                    ]
                    [ thumbnail technology, text technology.name ]
                ]
    in
    div [ class "flex flex-col gap-2 min-w-0", Html.Attributes.id partsId ]
        [ viewCategories config possible editing.category
        , ul [ class "menu menu-sm p-0 w-full flex-nowrap bg-base-200 h-96 max-md:h-48 overflow-y-auto" ] (List.map line (inCategory editing.category possible))
        ]


thumbnail : Technology -> Html msg
thumbnail technology =
    Picture.technology technology |> Maybe.map (Picture.view "size-8 shrink-0") |> Maybe.withDefault (text "")


inCategory : Maybe String -> List Technology -> List Technology
inCategory category list =
    if List.any (\one -> Just one.category == category) list then
        List.filter (\one -> Just one.category == category) list

    else
        list


viewCategories : Config msg -> List Technology -> Maybe String -> Html msg
viewCategories config list category =
    let
        add name_ names =
            if List.member name_ names then
                names

            else
                names ++ [ name_ ]

        choice ( id, name_ ) =
            option [ value id, selected (Maybe.withDefault "" category == id) ] [ text name_ ]
    in
    select [ class "select select-sm w-full", attribute "aria-label" "Technology category", onInput (ChooseCategory >> config.change) ]
        (List.map choice (( "", "All" ) :: (list |> List.map .category |> List.foldl add [] |> List.sort |> List.map (\one -> ( one, one )))))


{-| What the selected slot has or can have, or the selected part.
-}
viewSelection : Config msg -> Turn -> Editing -> Hull -> Html msg
viewSelection config turn editing hull =
    let
        slotOf index =
            Maybe.map2 (viewSlotContent config turn index)
                (hull.slots |> List.drop index |> List.head)
                (editing.plan.slots |> List.drop index |> List.head)

        content =
            case editing.slot |> Maybe.andThen slotOf of
                Just found ->
                    [ found ]

                Nothing ->
                    case editing.part |> Maybe.andThen (technologyNamed turn) of
                        Just technology ->
                            [ viewPart config 1 technology ]

                        Nothing ->
                            editing.last |> Maybe.andThen slotOf |> Maybe.map List.singleton |> Maybe.withDefault []
    in
    -- As high for each part, or for none: what is under it stays where it is
    div [ class "bg-base-200 p-2 min-h-44", attribute "data-testid" "selection" ] content


viewSlotContent : Config msg -> Turn -> Int -> Slot -> Fitting -> Html msg
viewSlotContent config turn index slot fitting =
    let
        set count =
            onClick (config.change (Put index count))

        step text_ name_ count useless =
            button [ type_ "button", class "btn btn-sm px-3", attribute "aria-label" name_, disabled useless, set count ] [ text text_ ]
    in
    if fitting.count == 0 then
        p [] [ text (capacity turn slot) ]

    else
        div [ class "flex gap-4 justify-between" ]
            [ technologyNamed turn fitting.part |> Maybe.map (viewPart config fitting.count) |> Maybe.withDefault (text "")
            , div [ class "flex gap-1 items-start" ]
                (if slot.required then
                    [ step "-" ("Remove " ++ fitting.part) 0 False ]

                 else
                    [ step "-" ("Remove " ++ fitting.part) (fitting.count - 1) False
                    , step "+" ("Add " ++ fitting.part) (fitting.count + 1) (fitting.count >= slot.count)
                    ]
                )
            ]


viewPart : Config msg -> Int -> Technology -> Html msg
viewPart config count technology =
    let
        amount =
            if count == 1 then
                "one " ++ technology.name

            else
                String.fromInt count ++ " " ++ technology.name ++ "s"
    in
    div [ class "grow flex flex-col gap-1" ]
        [ div [ class "flex flex-wrap gap-x-2 items-baseline" ]
            [ span [] [ text ("Cost of " ++ amount) ]
            , button [ type_ "button", class "link text-sm", onClick (config.show technology.name) ] [ text "Technology Browser" ]
            ]
        , div [ class "max-w-60" ]
            [ viewCost
                { minerals =
                    { ironium = count * technology.cost.minerals.ironium
                    , boranium = count * technology.cost.minerals.boranium
                    , germanium = count * technology.cost.minerals.germanium
                    }
                , resources = count * technology.cost.resources
                }
            , if technology.mass == 0 then
                text ""

              else
                Pane.rows [ ( "Mass:", number (count * technology.mass) ++ "kT" ) ]
            ]
        ]


{-| The sentence of the original. "Shields" becomes "Shield" for a single one, and "Torpedoes" becomes "Torpedo".
-}
capacity : Turn -> Slot -> String
capacity turn slot =
    let
        names =
            List.map (kindName turn slot.count) slot.kinds

        listed =
            case List.reverse names of
                (last :: (_ :: _)) as all ->
                    String.join ", " (List.reverse (List.drop 1 all)) ++ " or " ++ last

                _ ->
                    String.concat names
    in
    (if slot.required then
        "Requires exactly "

     else
        "Can hold up to "
    )
        ++ (if slot.count == 1 then
                "one "

            else
                String.fromInt slot.count ++ " "
           )
        ++ listed


{-| The turn has the names of the categories.
-}
kindName : Turn -> Int -> String -> String
kindName turn count kind =
    let
        many =
            turn.technologies |> List.filter (\one -> one.part == Just kind) |> List.head |> Maybe.map .category |> Maybe.withDefault kind
    in
    if count /= 1 then
        many

    else if String.endsWith "oes" many then
        String.dropRight 2 many

    else if String.endsWith "s" many then
        String.dropRight 1 many

    else
        many



-- BOTH


{-| A hull, with its picture if there is one: as large as a slot, on black, as in the original.
-}
viewHull : String -> Int -> Html msg -> Html msg
viewHull name_ number_ schematic =
    case Picture.hull name_ number_ of
        Just picture ->
            div [ class "flex gap-3 items-start max-sm:flex-col max-sm:items-center" ]
                [ div [ class "size-22 shrink-0 bg-black border border-base-content/40", attribute "data-testid" "hull-picture" ] [ Picture.view "size-full" picture ], div [ class "grow min-w-0 max-sm:w-full" ] [ schematic ] ]

        Nothing ->
            schematic


{-| The player chooses one of those of the hull. Without any, there is nothing to see: the design keeps the one that it has.
-}
viewPictures : Turn -> Blueprint -> Html Msg
viewPictures turn { hull, picture } =
    let
        all =
            List.range 0 (turn.designRules.pictures - 1) |> List.map (\one -> ( one, Picture.hull hull one ))

        choice ( one, found ) =
            button
                [ type_ "button"
                , class "size-16 border-2 cursor-pointer flex items-center justify-center"
                , classList [ ( "border-accent", one == picture ), ( "border-transparent hover:border-base-content/30", one /= picture ) ]
                , attribute "aria-label" ("Picture " ++ String.fromInt (one + 1))
                , attribute "aria-pressed"
                    (if one == picture then
                        "true"

                     else
                        "false"
                    )
                , onClick (SetPicture one)
                ]
                [ found |> Maybe.map (Picture.view "size-full") |> Maybe.withDefault (text (String.fromInt (one + 1))) ]
    in
    if List.all (Tuple.second >> (==) Nothing) all then
        text ""

    else
        div [ class "flex gap-1 justify-center" ] (List.map choice all)


{-| The slots can be chosen with an editor.
-}
viewSchematic : Turn -> String -> List Fitting -> Maybe ( Msg -> msg, Editing ) -> Maybe Design -> Html msg
viewSchematic turn name_ fittings editor figures =
    case hullNamed turn name_ of
        Just hull ->
            let
                all =
                    List.map (\slot -> { x = slot.x, y = slot.y, width = 2, height = 2 }) hull.slots ++ (hull.hold |> Maybe.map List.singleton |> Maybe.withDefault [])

                least f =
                    all |> List.map f |> List.minimum |> Maybe.withDefault 0

                most f =
                    all |> List.map f |> List.maximum |> Maybe.withDefault 2

                ( left, top ) =
                    ( least .x, least .y )

                ( width, height ) =
                    ( most (\one -> one.x + one.width) - left, most (\one -> one.y + one.height) - top )

                percent part whole =
                    String.fromFloat (100 * toFloat part / toFloat whole) ++ "%"

                place area =
                    [ style "left" (percent (area.x - left) width)
                    , style "top" (percent (area.y - top) height)
                    , style "width" (percent area.width width)
                    , style "height" (percent area.height height)
                    , class "absolute p-0.5"
                    ]

                slotAt index slot =
                    div (place { x = slot.x, y = slot.y, width = 2, height = 2 })
                        [ viewSlot turn hull editor index slot (fittings |> List.drop index |> List.head |> Maybe.withDefault { part = "", count = 0 }) ]

                holdAt area =
                    div (place area) [ viewHold hull figures ]
            in
            div [ class "mx-auto w-full", style "max-width" (String.fromFloat (2.75 * toFloat width) ++ "rem") ]
                [ div [ class "relative w-full", style "aspect-ratio" (String.fromInt width ++ " / " ++ String.fromInt height) ]
                    ((hull.hold |> Maybe.map (holdAt >> List.singleton) |> Maybe.withDefault []) ++ List.indexedMap slotAt hull.slots)
                ]

        Nothing ->
            text ""


viewSlot : Turn -> Hull -> Maybe ( Msg -> msg, Editing ) -> Int -> Slot -> Fitting -> Html msg
viewSlot turn hull editor index slot fitting =
    let
        content =
            if fitting.count > 0 then
                fitting.part

            else if List.length slot.kinds > 6 then
                "General Purpose"

            else
                String.join " " (List.map (kindName turn 1) slot.kinds)

        count =
            if fitting.count > 0 then
                String.fromInt fitting.count ++ " of " ++ String.fromInt slot.count

            else if slot.required then
                "needs " ++ String.fromInt slot.count

            else
                "up to " ++ String.fromInt slot.count

        shape =
            class "relative w-full h-full flex flex-col justify-between items-center p-0.5 border overflow-hidden text-center text-[0.65rem] leading-tight"

        picture =
            if fitting.count > 0 then
                technologyNamed turn fitting.part |> Maybe.andThen Picture.technology

            else
                Picture.slot slot.kinds

        inside =
            case picture of
                Just found ->
                    [ Picture.view "absolute inset-0 size-full" found
                    , span [ class "sr-only" ] [ text content ]
                    , span
                        [ class "absolute bottom-0.5 whitespace-nowrap px-0.5"
                        , classList [ ( "bg-base-300/80 rounded", fitting.count > 0 ) ]
                        ]
                        [ text count ]
                    ]

                Nothing ->
                    [ span [ classList [ ( "opacity-60", fitting.count == 0 ) ] ] [ text content ], span [ class "whitespace-nowrap" ] [ text count ] ]
    in
    case editor of
        Just ( msg, editing ) ->
            let
                -- What the mouse drags, or what the player clicked
                waiting =
                    case editing.drag of
                        Just drag ->
                            if drag.moves then
                                Just drag.part

                            else
                                editing.part

                        Nothing ->
                            editing.part

                isWaiting =
                    waiting |> Maybe.andThen (technologyNamed turn) |> Maybe.map (accepts hull slot) |> Maybe.withDefault False
            in
            button
                [ type_ "button"
                , Html.Attributes.id (slotId ++ String.fromInt index)
                , shape
                , title content
                , class "bg-base-300 cursor-pointer select-none"
                , noNativeDrag (msg StopNativeDrag)
                , if fitting.count > 0 then
                    onPress { part = fitting.part, from = Just index, all = fitting.count } |> Html.Attributes.map msg

                  else
                    class ""
                , classList [ ( "border-accent", isWaiting || editing.slot == Just index ), ( "border-base-content/30", not isWaiting && editing.slot /= Just index ) ]
                , attribute "aria-label" (content ++ ", " ++ count)
                , attribute "aria-pressed"
                    (if editing.slot == Just index then
                        "true"

                     else
                        "false"
                    )
                , on "click"
                    (Decode.map2 (\shift ctrl -> msg (ClickSlot index { shift = shift, ctrl = ctrl }))
                        (Decode.field "shiftKey" Decode.bool)
                        (Decode.field "ctrlKey" Decode.bool)
                    )
                ]
                inside

        Nothing ->
            div [ shape, title content, class "bg-base-300 border-base-content/30" ] inside


viewHold : Hull -> Maybe Design -> Html msg
viewHold hull figures =
    let
        lines =
            if hull.starbase then
                [ "Space Dock", hull.dock |> Maybe.map (\mass -> number mass ++ "kT") |> Maybe.withDefault "Unlimited" ]

            else
                [ "Cargo", (figures |> Maybe.map (.cargoCapacity >> number) |> Maybe.withDefault "") ++ "kT", "Max" ]
    in
    div [ class "w-full h-full bg-base-200 border border-base-content/20 flex flex-col justify-center items-center text-center text-xs" ]
        (List.map (\line -> span [] [ text line ]) lines)


viewCost : Turn.Cost -> Html msg
viewCost { minerals, resources } =
    div []
        [ Pane.minerals (always identity) [ ( "Ironium", minerals.ironium ), ( "Boranium", minerals.boranium ), ( "Germanium", minerals.germanium ) ]
        , Pane.rows [ ( "Resources", number resources ) ]
        ]


{-| A design as it is, for the other parts of the client.
-}
viewSheet : Turn -> Bool -> Design -> Html msg
viewSheet turn starbase design =
    div [ class "flex flex-col gap-4" ]
        [ viewHull design.hull design.picture (viewSchematic turn design.hull (Maybe.withDefault [] design.slots) Nothing (Just design))
        , viewFigures { bare = design.slots == Nothing, name = design.name } turn starbase design
        ]


{-| `bare` is for a hull alone.
-}
viewFigures : { bare : Bool, name : String } -> Turn -> Bool -> Design -> Html msg
viewFigures { bare, name } turn starbase design =
    let
        unless hidden rows =
            if hidden then
                []

            else
                rows
    in
    div [ class "grid gap-x-8 gap-y-3 sm:grid-cols-2 items-start" ]
        [ div []
            [ h2 []
                [ text
                    ("Cost of one "
                        ++ name
                        ++ (if bare then
                                " Hull"

                            else
                                ""
                           )
                    )
                ]
            , viewCost design.cost
            , Pane.rows (unless starbase [ ( "Mass:", number design.mass ++ "kT" ) ])
            ]
        , Pane.rows
            (List.concat
                [ unless starbase [ ( "Max Fuel:", number design.fuelCapacity ++ "mg" ) ]
                , [ ( "Armor:", number design.armor ++ "dp" ) ]
                , unless bare
                    [ ( "Shields:"
                      , if design.shields == 0 then
                            "(none)"

                        else
                            number design.shields ++ "dp"
                      )
                    ]
                , unless (bare || design.rating == 0) [ ( "Rating:", number design.rating ) ]
                , unless bare
                    [ ( "Cloak/Jam:", String.fromInt design.cloak ++ "%/" ++ String.fromInt design.jamming ++ "%" )
                    , ( "Initiative/Moves:", String.fromInt design.initiative ++ " / " ++ Format.moves design.moves )
                    ]
                , unless (bare || starbase) (design.scanner |> Maybe.map (\scanner -> [ ( "Scanner Range:", scannerText scanner ) ]) |> Maybe.withDefault [])
                , unless (design.maxPopulation == 0 || design.owner /= turn.player) [ ( "Max Population:", number design.maxPopulation ) ]
                ]
            )
        ]


scannerText : Turn.DesignScanner -> String
scannerText { normal, penetrating, cloaks } =
    if cloaks >= 100 then
        String.fromInt normal ++ " / " ++ String.fromInt penetrating

    else
        String.fromInt normal ++ "/" ++ String.fromInt penetrating ++ "/" ++ String.fromInt cloaks ++ "%"


viewComponents : Config msg -> Turn -> State -> Html msg
viewComponents config turn state =
    let
        kinds =
            turn.technologies |> List.filterMap .hull |> List.filter (\hull -> hull.starbase == state.starbases) |> List.concatMap .slots |> List.concatMap .kinds

        possible =
            turn.technologies |> List.filter (\one -> isAvailable one && (one.part |> Maybe.map (\kind -> List.member kind kinds) |> Maybe.withDefault False))

        list =
            inCategory state.category possible

        present =
            case List.filter (\one -> Just one.name == state.chosen) list of
                found :: _ ->
                    Just found

                [] ->
                    List.head list

        line technology =
            li []
                [ button
                    [ type_ "button"
                    , classList [ ( "menu-active", Just technology.name == Maybe.map .name present ) ]
                    , onClick (config.change (Choose technology.name))
                    ]
                    [ thumbnail technology, text technology.name ]
                ]
    in
    div [ class "grid gap-6 lg:grid-cols-[16rem_minmax(0,1fr)]" ]
        [ div [ class "flex flex-col gap-2" ]
            [ viewCategories config possible state.category
            , ul [ class "menu menu-sm p-0 w-full flex-nowrap bg-base-200 h-96 max-md:h-48 overflow-y-auto" ] (List.map line list)
            ]
        , present |> Maybe.map (Technologies.viewTechnology turn) |> Maybe.withDefault (text "")
        ]
