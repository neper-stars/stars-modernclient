module Diamond exposing (Config, Item, Msg, State, forRightButton, init, menu, menuOf, subscriptions, update, view)

{-| The blue diamonds of the original (DrawDiamond in mineui.c): press, go to an entry of the menu, release. A click without
moving leaves the menu open. Both buttons of the mouse do it here, and a finger.
-}

import Browser.Dom
import Browser.Events
import Html exposing (Attribute, Html, button, div, span, text)
import Html.Attributes exposing (attribute, class, id, style, tabindex, title, type_)
import Html.Events exposing (custom, on, preventDefaultOn)
import Json.Decode as Decode exposing (Decoder)
import Svg exposing (polygon, svg)
import Svg.Attributes
import Task


{-| The diamond whose menu is open.
-}
type State
    = Closed
    | Open { name : String, place : Maybe Browser.Dom.Element, current : Maybe Int }


init : State
init =
    Closed


{-| `Step` has the number of entries, and where to go from the present one.
-}
type Msg
    = Press String
    | GotPlace String (Result Browser.Dom.Error Browser.Dom.Element)
    | PointAt Int
    | Step Int Int
    | Close
    | Cancel
    | Ignored


{-| `choose` closes the menu, then does what the entry says.
-}
type alias Config msg =
    { state : State
    , toMsg : Msg -> msg
    , choose : msg -> msg
    }


{-| `isNow` is for entries of which one is chosen.
-}
type alias Item msg =
    { name : String
    , isNow : Maybe Bool
    , msg : msg
    }


update : Msg -> State -> ( State, Cmd Msg )
update msg state =
    case ( msg, state ) of
        ( Press name, Open open ) ->
            if open.name == name then
                ( Closed, Cmd.none )

            else
                opening name

        ( Press name, Closed ) ->
            opening name

        ( GotPlace name (Ok place), Open open ) ->
            if open.name == name then
                ( Open { open | place = Just place }, focus menuId )

            else
                ( state, Cmd.none )

        ( GotPlace _ (Err _), _ ) ->
            ( Closed, Cmd.none )

        ( PointAt item, Open open ) ->
            ( Open { open | current = Just item }, focus (itemId item) )

        ( Step count step, Open open ) ->
            let
                item =
                    case open.current of
                        Just current ->
                            modBy (max 1 count) (current + step)

                        Nothing ->
                            if step > 0 then
                                0

                            else
                                count - 1
            in
            ( Open { open | current = Just item }, focus (itemId item) )

        ( Close, _ ) ->
            ( Closed, Cmd.none )

        -- With the keyboard, the player is then where they were
        ( Cancel, Open open ) ->
            ( Closed, focus (diamondId open.name) )

        _ ->
            ( state, Cmd.none )


opening : String -> ( State, Cmd Msg )
opening name =
    ( Open { name = name, place = Nothing, current = Nothing }
    , Browser.Dom.getElement (diamondId name) |> Task.attempt (GotPlace name)
    )


focus : String -> Cmd Msg
focus place =
    Browser.Dom.focus place |> Task.attempt (always Ignored)


{-| A release outside of the menu closes it, but not on the diamond itself.
-}
subscriptions : State -> Sub Msg
subscriptions state =
    case state of
        Open { name } ->
            Decode.field "target" (isInside (\one -> one == diamondId name || String.startsWith menuId one) 3)
                |> Decode.andThen
                    (\inside ->
                        if inside then
                            Decode.fail "in the menu"

                        else
                            Decode.succeed Close
                    )
                |> Browser.Events.onMouseUp

        Closed ->
            Sub.none


{-| Is this element such a one, or in one? It looks at some of its parents only.
-}
isInside : (String -> Bool) -> Int -> Decoder Bool
isInside isWanted parents =
    Decode.field "id" Decode.string
        |> Decode.andThen
            (\one ->
                if isWanted one then
                    Decode.succeed True

                else if parents > 0 then
                    Decode.oneOf [ Decode.field "parentElement" (isInside isWanted (parents - 1)), Decode.succeed False ]

                else
                    Decode.succeed False
            )



-- VIEW


menuId : String
menuId =
    "diamond-menu"


itemId : Int -> String
itemId number =
    menuId ++ "-" ++ String.fromInt number


diamondId : String -> String
diamondId name =
    "diamond-of-" ++ String.replace " " "-" name


{-| The entries are in groups, with a line between them.
-}
view : Config msg -> String -> List (List (Item msg)) -> Html msg
view config name =
    menuOf config { name = name, place = "inline-flex shrink-0", look = "p-0.5 pointer-coarse:p-2 hover:brightness-150" } [ diamond ]


{-| The same menu, for something else than a diamond.
-}
menuOf : Config msg -> { name : String, place : String, look : String } -> List (Html msg) -> List (List (Item msg)) -> Html msg
menuOf config { name, place, look } shown groups =
    let
        isOpen =
            case config.state of
                Open open ->
                    open.name == name

                Closed ->
                    False
    in
    div [ class place ]
        [ button
            [ type_ "button"
            , id (diamondId name)
            , title name
            , attribute "aria-label" name
            , attribute "aria-haspopup" "menu"
            , attribute "aria-expanded"
                (if isOpen then
                    "true"

                 else
                    "false"
                )
            , class "cursor-pointer"
            , class look
            , on "pointerdown" (Decode.succeed (config.toMsg (Press name)))
            , on "click" (byKeyboard (config.toMsg (Press name)))
            , noNativeMenu config
            ]
            shown
        , menu config { name = name, label = name } groups
        ]


{-| The menu alone, while it is open.
-}
menu : Config msg -> { name : String, label : String } -> List (List (Item msg)) -> Html msg
menu config { name, label } groups =
    case config.state of
        Open open ->
            case ( open.name == name, open.place ) of
                ( True, Just element ) ->
                    viewMenu config label element groups

                _ ->
                    text ""

        Closed ->
            text ""


{-| For something that opens the menu of this name with the right button, or with the key for menus: the main button does
something else.
-}
forRightButton : Config msg -> String -> List (Attribute msg)
forRightButton config name =
    let
        ifButton isWanted decoder =
            Decode.field "button" Decode.int
                |> Decode.andThen
                    (\number ->
                        if isWanted number then
                            decoder

                        else
                            Decode.fail "another button"
                    )

        press =
            config.toMsg (Press name)
    in
    [ id (diamondId name)
    , tabindex -1
    , class "outline-none"
    , on "pointerdown" (ifButton ((==) 2) (Decode.succeed press))

    -- That of the mouse comes after the button, that opened it already
    , preventDefaultOn "contextmenu" (Decode.oneOf [ ifButton ((==) 2) (Decode.succeed ( config.toMsg Ignored, True )), Decode.succeed ( press, True ) ])
    ]


diamond : Html msg
diamond =
    let
        shape points color =
            polygon [ Svg.Attributes.points points, Svg.Attributes.fill color ] []
    in
    svg [ Svg.Attributes.class "size-4 pointer-events-none", Svg.Attributes.viewBox "0 0 16 16", attribute "aria-hidden" "true" ]
        [ shape "8,0 0,8 8,16" "#dcddde", shape "8,0 16,8 8,16" "#72767d", shape "8,3 13,8 8,13 3,8" "#2b50ff" ]


viewMenu : Config msg -> String -> Browser.Dom.Element -> List (List (Item msg)) -> Html msg
viewMenu config name { element, viewport } groups =
    let
        px amount =
            String.fromFloat amount ++ "px"

        ( x, y ) =
            ( element.x - viewport.x, element.y - viewport.y )

        -- Towards the side that has the most place
        across =
            if x > viewport.width / 2 then
                style "right" (px (viewport.width - x - element.width))

            else
                style "left" (px x)

        ( along, room ) =
            if y > viewport.height / 2 then
                ( style "bottom" (px (viewport.height - y)), y )

            else
                ( style "top" (px (y + element.height)), viewport.height - y - element.height )

        count =
            List.sum (List.map List.length groups)

        starts =
            List.foldl (\group ( first, all ) -> ( first + List.length group, all ++ [ first ] )) ( 0, [] ) groups |> Tuple.second

        viewGroup first group =
            div [ attribute "role" "none", class "not-first:border-t border-base-content/20 not-first:mt-1 not-first:pt-1 empty:hidden" ]
                (List.indexedMap (\index -> viewItem config (first + index)) group)
    in
    div
        [ id menuId
        , attribute "role" "menu"
        , attribute "aria-label" name
        , tabindex -1
        , class "fixed z-50 overflow-y-auto max-w-full py-1 bg-base-300 border border-base-content/30 shadow-lg text-sm outline-none"
        , across
        , along
        , style "max-height" (px (room - 4))
        , on "focusout" (leaving |> Decode.map (always (config.toMsg Close)))
        , custom "keydown" (menuKey count |> Decode.map (\key -> { message = config.toMsg key, stopPropagation = True, preventDefault = key /= Ignored }))
        , noNativeMenu config
        ]
        (List.map2 viewGroup starts groups)


viewItem : Config msg -> Int -> Item msg -> Html msg
viewItem config number { name, isNow, msg } =
    button
        [ type_ "button"
        , id (itemId number)
        , case isNow of
            Just True ->
                attribute "aria-checked" "true"

            Just False ->
                attribute "aria-checked" "false"

            Nothing ->
                class ""
        , attribute "role" (isNow |> Maybe.map (always "menuitemradio") |> Maybe.withDefault "menuitem")
        , tabindex -1
        , class "flex gap-2 w-full px-2 py-1 pointer-coarse:py-2 text-left whitespace-nowrap cursor-pointer hover:bg-primary focus:bg-primary outline-none"

        -- The button was pressed on the diamond: that is not a click here
        , on "pointerup" (Decode.succeed (config.choose msg))
        , on "click" (byKeyboard (config.choose msg))
        , on "pointerenter" (Decode.succeed (config.toMsg (PointAt number)))
        ]
        [ span [ class "w-3 shrink-0 pointer-events-none", attribute "aria-hidden" "true" ]
            [ text
                (if isNow == Just True then
                    "✓"

                 else
                    ""
                )
            ]
        , text name
        ]


noNativeMenu : Config msg -> Html.Attribute msg
noNativeMenu { toMsg } =
    preventDefaultOn "contextmenu" (Decode.succeed ( toMsg Ignored, True ))


{-| The other clicks come after a release, that was already seen.
-}
byKeyboard : msg -> Decoder msg
byKeyboard msg =
    Decode.field "detail" Decode.int
        |> Decode.andThen
            (\clicks ->
                if clicks == 0 then
                    Decode.succeed msg

                else
                    Decode.fail "by a pointer"
            )


{-| Fails when the focus stays in the menu.
-}
leaving : Decoder ()
leaving =
    Decode.field "relatedTarget" (Decode.nullable (Decode.field "id" Decode.string))
        |> Decode.andThen
            (\to ->
                if Maybe.map (String.startsWith menuId) to == Just True then
                    Decode.fail "still in the menu"

                else
                    Decode.succeed ()
            )


{-| The keys of the menu are not for the map nor for the dialog too.
-}
menuKey : Int -> Decoder Msg
menuKey count =
    Decode.field "key" Decode.string
        |> Decode.map
            (\key ->
                case key of
                    "ArrowDown" ->
                        Step count 1

                    "ArrowUp" ->
                        Step count -1

                    "Escape" ->
                        Cancel

                    _ ->
                        Ignored
            )
