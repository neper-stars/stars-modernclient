module Production exposing (Msg(..), State, add, apply, down, init, orders, remove, selectLine, selectProduct, setLeftovers, up, update, view)

{-| The dialog where the player changes the queue of a planet. Nothing is ordered until they accept it.
-}

import Dialog
import Diamond
import Format exposing (number)
import Html exposing (Html, button, dd, div, dl, dt, h3, input, label, li, p, span, text, ul)
import Html.Attributes exposing (attribute, checked, class, classList, disabled, title, type_)
import Html.Events exposing (on, onCheck, onClick)
import Json.Decode as Decode
import Order exposing (Order)
import Pane
import Templates exposing (Template)
import Turn exposing (Buildable, Cost, Economy, Planet, Product(..), Production, QueueItem)


{-| `line` is the selected one of the queue, from 1: 0 is its top. New products come after it. `amount` is how many are
added or removed at once.
-}
type alias State =
    { items : List QueueItem
    , leftovers : Bool
    , product : Maybe ( Product, Bool )
    , line : Int
    , amount : Int
    }


{-| As in the original, the last line that is not automatic is selected.
-}
init : Economy -> State
init economy =
    let
        items =
            List.map (\{ product, auto, count } -> { product = product, auto = auto, count = count }) economy.queue
    in
    { items = items
    , leftovers = economy.researchGetsLeftovers
    , product = List.head economy.products |> Maybe.map (\{ product, auto } -> ( product, auto ))
    , line = items |> List.indexedMap Tuple.pair |> List.filter (Tuple.second >> .auto >> not) |> List.reverse |> List.head |> Maybe.map (Tuple.first >> (+) 1) |> Maybe.withDefault 0
    , amount = 1
    }


{-| What the state changes in the planet as it was.
-}
orders : Planet -> Economy -> State -> List Order
orders planet economy state =
    let
        before =
            init economy
    in
    List.concat
        [ if state.leftovers /= before.leftovers then
            [ Order.ChangeSettings { planet = planet.id, researchGetsLeftovers = state.leftovers, route = economy.route, packets = economy.packets } ]

          else
            []
        , if state.items /= before.items then
            [ Order.ChangeQueue planet.id state.items ]

          else
            []
        ]


type Msg
    = SelectProduct ( Product, Bool )
    | SelectLine Int
    | SetAmount Int
    | Add
    | AddThis ( Product, Bool )
    | Remove
    | RemoveThis Int
    | Up
    | Down
    | Clear
    | SetLeftovers Bool
    | Apply Template
    | With { shift : Bool, ctrl : Bool } Msg


{-| `products` are what the planet can build.
-}
update : List Buildable -> Msg -> State -> State
update products msg state =
    case msg of
        SelectProduct product ->
            selectProduct product state

        SelectLine line ->
            selectLine line state

        SetAmount amount ->
            { state | amount = amount }

        Add ->
            add products state

        AddThis product ->
            state |> selectProduct product |> add products

        Remove ->
            remove state

        RemoveThis line ->
            state |> selectLine line |> remove

        Up ->
            up state

        Down ->
            down state

        Clear ->
            { state | items = [], line = 0 }

        SetLeftovers leftovers ->
            setLeftovers leftovers state

        Apply template ->
            apply products template state

        With keys one ->
            let
                after =
                    update products one { state | amount = amountWith keys state.amount }
            in
            { after | amount = state.amount }


{-| As in the original: 10 with Shift, 100 with Ctrl, and as many as possible with both. Without any, what the buttons say.
-}
amountWith : { shift : Bool, ctrl : Bool } -> Int -> Int
amountWith { shift, ctrl } chosen =
    case ( shift, ctrl ) of
        ( True, True ) ->
            1020

        ( False, True ) ->
            100

        ( True, False ) ->
            10

        ( False, False ) ->
            chosen


{-| A click or a double click, with the keys that are down. Command is the Ctrl of a Mac, where Ctrl makes a right click.
-}
onWith : String -> (Msg -> msg) -> Msg -> Html.Attribute msg
onWith event change msg =
    on event
        (Decode.map3 (\shift ctrl meta -> change (With { shift = shift, ctrl = ctrl || meta } msg))
            (Decode.field "shiftKey" Decode.bool)
            (Decode.field "ctrlKey" Decode.bool)
            (Decode.field "metaKey" Decode.bool)
        )


{-| The automatic orders of the template take the place of those of the queue, after the rest. A race may not build some of them.
-}
apply : List Buildable -> Template -> State -> State
apply products template state =
    let
        items =
            List.filter (.auto >> not) state.items ++ List.filter (\item -> List.any (same item) products) template.items
    in
    { state | items = items, leftovers = template.leftovers } |> selectLine state.line


setLeftovers : Bool -> State -> State
setLeftovers leftovers state =
    { state | leftovers = leftovers }


selectProduct : ( Product, Bool ) -> State -> State
selectProduct product state =
    { state | product = Just product }


selectLine : Int -> State -> State
selectLine line state =
    { state | line = clamp 0 (List.length state.items) line }


same : { a | product : Product, auto : Bool } -> { b | product : Product, auto : Bool } -> Bool
same a b =
    a.product == b.product && a.auto == b.auto


{-| How many more the queue can have, Nothing without any limit.
-}
left : List QueueItem -> Buildable -> Maybe Int
left items buildable =
    buildable.limit |> Maybe.map (\limit -> max 0 (limit - (items |> List.filter (same buildable) |> List.map .count |> List.sum)))


{-| After the selected line, or in this line or in the next one when they have the same product.
-}
add : List Buildable -> State -> State
add products state =
    case products |> List.filter (\{ product, auto } -> Just ( product, auto ) == state.product) |> List.head of
        Just buildable ->
            let
                count =
                    min state.amount buildable.inLine |> min (left state.items buildable |> Maybe.withDefault state.amount)

                at index =
                    state.items |> List.drop (index - 1) |> List.head

                isSame index =
                    index > 0 && (at index |> Maybe.map (same buildable) |> Maybe.withDefault False)

                more index =
                    { state
                        | line = index
                        , items =
                            List.indexedMap
                                (\i item ->
                                    if i + 1 == index then
                                        { item | count = max item.count (min buildable.inLine (item.count + count)) }

                                    else
                                        item
                                )
                                state.items
                    }
            in
            if count <= 0 then
                state

            else if isSame state.line then
                more state.line

            else if isSame (state.line + 1) then
                more (state.line + 1)

            else
                { state
                    | line = state.line + 1
                    , items =
                        List.take state.line state.items
                            ++ ({ product = buildable.product, auto = buildable.auto, count = count } :: List.drop state.line state.items)
                }

        Nothing ->
            state


remove : State -> State
remove state =
    case state.items |> List.drop (state.line - 1) |> List.head of
        Just item ->
            if state.line == 0 then
                state

            else if item.count > state.amount then
                { state | items = replace state.line [ { item | count = item.count - state.amount } ] state.items }

            else
                { state | items = replace state.line [] state.items } |> selectLine state.line

        Nothing ->
            state


replace : Int -> List a -> List a -> List a
replace line new list =
    List.take (line - 1) list ++ new ++ List.drop line list


up : State -> State
up state =
    if state.line < 2 then
        state

    else
        { state | items = swap (state.line - 1) state.items, line = state.line - 1 }


down : State -> State
down state =
    if state.line == 0 || state.line >= List.length state.items then
        state

    else
        { state | items = swap state.line state.items, line = state.line + 1 }


{-| A line and the next one.
-}
swap : Int -> List a -> List a
swap line list =
    case List.drop (line - 1) list of
        a :: b :: rest ->
            List.take (line - 1) list ++ (b :: a :: rest)

        _ ->
            list



-- VIEW


type alias Config msg =
    { change : Msg -> msg
    , ok : msg
    , cancel : msg
    , previous : Maybe msg
    , next : Maybe msg
    , templates : List Template
    , customize : msg
    , diamond : Diamond.Config msg
    }


{-| `planet` and `economy` already have the forecasts of the queue of the state.
-}
view : Config msg -> Planet -> Economy -> State -> Html msg
view config planet economy state =
    let
        products =
            List.filter (left state.items >> (/=) (Just 0)) economy.products

        selected =
            products |> List.filter (\{ product, auto } -> Just ( product, auto ) == state.product) |> List.head

        -- The forecast of an older queue can still be here for an instant
        forecasts =
            if List.map (\{ product, auto, count } -> { product = product, auto = auto, count = count }) economy.queue == state.items then
                List.map Just economy.queue

            else
                List.map (always Nothing) state.items

        lines =
            List.map2 Tuple.pair state.items forecasts

        group title list =
            if List.isEmpty list then
                []

            else
                li [ class "font-bold opacity-70 px-2 pt-1" ] [ text title ] :: List.map (viewProduct config selected) list
    in
    Dialog.view { title = "Production Queue for " ++ planet.name, cancel = config.cancel }
        [ div [ class "grid gap-2 sm:grid-cols-[1fr_auto_1fr] min-h-0" ]
            [ div [ class "flex flex-col gap-2 min-w-0" ]
                [ ul [ class "list-box h-40 sm:h-72 py-1", attribute "aria-label" "Products" ]
                    (group "Ships" (List.filter (.product >> isShip) products)
                        ++ group "Starbases" (List.filter (.product >> isStarbase) products)
                        ++ group "Planetary Structures" (List.filter (\{ product } -> not (isShip product || isStarbase product)) products)
                    )
                , selected |> Maybe.map (\{ cost } -> viewCost cost 1) |> Maybe.withDefault (room (viewCost nothing 1))
                ]
            , div [ class "flex flex-wrap sm:flex-col sm:flex-nowrap gap-1 sm:w-28" ]
                ([ command config "Add ->" (selected == Nothing) Add
                 , command config "<- Remove" (state.line == 0) Remove
                 , command config "Item Up" (state.line < 2) Up
                 , command config "Item Down" (state.line == 0 || state.line >= List.length state.items) Down
                 , command config "Clear" (List.isEmpty state.items) Clear
                 ]
                    ++ [ div [ class "flex gap-1 sm:grid sm:grid-cols-2 sm:mt-2", attribute "role" "group", attribute "aria-label" "Quantity" ]
                            (List.map (viewAmount config state.amount) [ 1, 10, 100, 1000 ])
                       ]
                )
            , div [ class "flex flex-col gap-2 min-w-0" ]
                [ ul [ class "list-box h-40 sm:h-72 py-1", attribute "aria-label" "Production Queue" ]
                    (choice (state.line == 0) [ onClick (config.change (SelectLine 0)) ] [ span [ class "grow text-center" ] [ text "--- Top of the Queue ---" ] ]
                        :: List.indexedMap (viewLine config economy state) lines
                    )
                , List.drop (state.line - 1) lines
                    |> List.head
                    |> Maybe.andThen (\( item, forecast ) -> forecast |> Maybe.map (\line -> viewDetails line item.count))
                    |> Maybe.andThen
                        (\details ->
                            if state.line == 0 then
                                Nothing

                            else
                                Just details
                        )
                    |> Maybe.withDefault (room (viewDetails { cost = nothing, percent = 0, auto = False, first = 1, last = 1 } 1))
                ]
            ]
        , label [ class "flex gap-2 items-center" ]
            [ input [ type_ "checkbox", class "checkbox checkbox-sm", checked state.leftovers, onCheck (SetLeftovers >> config.change) ] []
            , text "Contribute only leftover resources to research"
            ]
        , viewTemplates config
        , div [ class "flex flex-wrap justify-end gap-2" ]
            [ neighbour "Prev" config.previous
            , neighbour "Next" config.next
            , button [ type_ "button", class "btn btn-sm btn-primary", onClick config.ok ] [ text "OK" ]
            , button [ type_ "button", class "btn btn-sm", onClick config.cancel ] [ text "Cancel" ]
            ]
        ]


viewTemplates : Config msg -> Html msg
viewTemplates { change, templates, customize, diamond } =
    let
        entry name msg =
            { name = name, isNow = Nothing, msg = msg }
    in
    div [ class "flex gap-1 items-center" ]
        [ Diamond.view diamond
            "Production templates"
            [ List.map (\template -> entry template.name (change (Apply template))) templates
            , [ entry "<Customize>" customize ]
            ]
        , span [ class "opacity-70" ] [ text "Apply or define a production template" ]
        ]


isShip : Product -> Bool
isShip product =
    case product of
        ShipDesign _ ->
            True

        _ ->
            False


isStarbase : Product -> Bool
isStarbase product =
    case product of
        StarbaseDesign _ ->
            True

        _ ->
            False


neighbour : String -> Maybe msg -> Html msg
neighbour name action =
    button
        [ type_ "button"
        , class "btn btn-sm"
        , case action of
            Just msg ->
                onClick msg

            Nothing ->
                disabled True
        ]
        [ text name ]


command : Config msg -> String -> Bool -> Msg -> Html msg
command { change } name useless msg =
    button
        [ type_ "button"
        , class "btn btn-sm px-1"
        , disabled useless
        , if msg == Add || msg == Remove then
            title "Shift-click: 10, Ctrl-click: 100"

          else
            class ""
        , onWith "click" change msg
        ]
        [ text name ]


viewAmount : Config msg -> Int -> Int -> Html msg
viewAmount { change } chosen amount =
    button
        [ type_ "button"
        , class "btn btn-xs px-1"
        , classList [ ( "btn-primary", chosen == amount ) ]
        , pressed (chosen == amount)
        , onClick (change (SetAmount amount))
        ]
        [ text ("x" ++ String.fromInt amount) ]


pressed : Bool -> Html.Attribute msg
pressed yes =
    attribute "aria-pressed"
        (if yes then
            "true"

         else
            "false"
        )


choice : Bool -> List (Html.Attribute msg) -> List (Html msg) -> Html msg
choice chosen attributes content =
    li []
        [ button
            ([ type_ "button"
             , class "w-full flex justify-between gap-2 text-left px-2 cursor-pointer select-none"
             , classList [ ( "bg-primary text-primary-content", chosen ), ( "hover:bg-base-300", not chosen ) ]
             , pressed chosen
             ]
                ++ attributes
            )
            content
        ]


viewProduct : Config msg -> Maybe Buildable -> Buildable -> Html msg
viewProduct { change } selected buildable =
    let
        product =
            ( buildable.product, buildable.auto )
    in
    choice (selected == Just buildable)
        [ onClick (change (SelectProduct product)), onWith "dblclick" change (AddThis product) ]
        [ text
            (buildable.name
                ++ (if buildable.auto then
                        " (Auto Build)"

                    else
                        ""
                   )
            )
        ]


viewLine : Config msg -> Economy -> State -> Int -> ( QueueItem, Maybe Production ) -> Html msg
viewLine { change } economy state index ( item, forecast ) =
    let
        chosen =
            state.line == index + 1

        name =
            Format.production { name = Turn.nameIn economy item, auto = item.auto, count = item.count }
    in
    choice chosen
        [ onClick (change (SelectLine (index + 1))), onWith "dblclick" change (RemoveThis (index + 1)) ]
        [ span
            [ class
                (case ( chosen, forecast ) of
                    ( False, Just line ) ->
                        Pane.scheduleColor line

                    _ ->
                        ""
                )
            ]
            [ text name ]
        , span [ class "shrink-0" ] [ text (forecast |> Maybe.map Format.schedule |> Maybe.withDefault "") ]
        ]


{-| What the player does not see yet has its place, or the dialog grows when it appears.
-}
room : Html msg -> Html msg
room content =
    div [ class "invisible" ] [ content ]


nothing : Cost
nothing =
    { minerals = { ironium = 0, boranium = 0, germanium = 0 }, resources = 0 }


viewCost : Cost -> Int -> Html msg
viewCost { minerals, resources } count =
    div []
        [ h3 [ class "font-bold opacity-70" ] [ text "Required Minerals:" ]
        , Pane.minerals (always identity)
            [ ( "Ironium", minerals.ironium * count )
            , ( "Boranium", minerals.boranium * count )
            , ( "Germanium", minerals.germanium * count )
            ]
        , dl [ class "grid grid-cols-2" ] [ dt [] [ text "Resources" ], dd [ class "text-right" ] [ text (number (resources * count)) ] ]
        ]


viewDetails : { a | cost : Cost, percent : Int, auto : Bool, first : Int, last : Int } -> Int -> Html msg
viewDetails line count =
    div []
        [ viewCost line.cost count
        , p [ class "font-bold" ] [ text (String.fromInt line.percent ++ "% Done, Completion " ++ Format.schedule line) ]
        ]
