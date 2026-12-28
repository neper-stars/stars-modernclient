module Layout exposing (Arrangement, Border(..), Drag, Layout(..), Msg(..), Sizes, attributes, choose, decoder, encode, init, isSmall, layouts, now, resize, update, viewBorder, viewCover)

{-| The window layouts of the original (RefitFrameChildren in mdi.c): the sizes of the panes, that the player changes by
their borders. The command pane takes the height that the messages and the summary leave. Where each pane is, is in
styles/main.css. Small screens like phones have their own arrangement, without borders.
-}

import Browser.Dom
import Drag
import Html exposing (Attribute, Html, div, text)
import Html.Attributes exposing (attribute, class, tabindex)
import Html.Events exposing (custom)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Task


type Layout
    = Large
    | Medium
    | Small


layouts : List ( Layout, String )
layouts =
    [ ( Large, "Large Screen" ), ( Medium, "Medium Screen" ), ( Small, "Small Screen" ) ]


{-| In pixels.
-}
type alias Sizes =
    { width : Int
    , messages : Int
    , summary : Int
    }


{-| `chosen` is Nothing until the player chooses: then the window decides. As in the original, Large has its sizes, and the
two others share theirs.
-}
type alias Arrangement =
    { chosen : Maybe Layout
    , toolbar : Bool
    , large : Sizes
    , medium : Sizes
    }


init : Arrangement
init =
    { chosen = Nothing
    , toolbar = True
    , large = { width = 446, messages = 170, summary = 300 }
    , medium = { width = 446, messages = 150, summary = 190 }
    }


{-| In a window of this size. Three panes one under the other need a high one.
-}
now : { a | width : Float, height : Float } -> Arrangement -> Layout
now window { chosen } =
    case chosen of
        Just layout ->
            layout

        Nothing ->
            if window.width >= 1600 && window.height >= 900 then
                Large

            else
                Medium


choose : Layout -> Arrangement -> Arrangement
choose layout arrangement =
    { arrangement | chosen = Just layout }


isSmall : Layout -> Bool
isSmall layout =
    layout == Small


sizesOf : Layout -> Arrangement -> Sizes
sizesOf layout { large, medium } =
    if layout == Large then
        large

    else
        medium


setSizes : Layout -> Sizes -> Arrangement -> Arrangement
setSizes layout sizes arrangement =
    if layout == Large then
        { arrangement | large = sizes }

    else
        { arrangement | medium = sizes }



-- BORDERS


{-| At the right of the command pane, over the messages, and over the summary.
-}
type Border
    = Beside
    | OverMessages
    | OverSummary


{-| `most` is the size of all the panes, once it is known.
-}
type alias Drag =
    { border : Border
    , start : Maybe Drag.Point
    , sizes : Sizes
    , most : Maybe { width : Float, height : Float }
    }


type Msg
    = Take Border
    | GotMost (Result Browser.Dom.Error Browser.Dom.Element)
    | Move Drag.Point
    | Drop
    | Step Border Int


{-| `isDone` is false while the player still moves a border.
-}
update : String -> Layout -> Msg -> Arrangement -> Maybe Drag -> { arrangement : Arrangement, drag : Maybe Drag, cmd : Cmd Msg, isDone : Bool }
update id layout msg arrangement drag =
    let
        sizes =
            sizesOf layout arrangement
    in
    case msg of
        Take border ->
            { arrangement = arrangement
            , drag = Just { border = border, start = Nothing, sizes = sizes, most = Nothing }
            , cmd = Browser.Dom.getElement id |> Task.attempt GotMost
            , isDone = False
            }

        GotMost (Ok { element }) ->
            { arrangement = arrangement, drag = Maybe.map (\one -> { one | most = Just { width = element.width, height = element.height } }) drag, cmd = Cmd.none, isDone = False }

        GotMost (Err _) ->
            { arrangement = arrangement, drag = drag, cmd = Cmd.none, isDone = False }

        Move point ->
            case drag of
                Just one ->
                    let
                        start =
                            Maybe.withDefault point one.start

                        by =
                            if one.border == Beside then
                                round (point.x - start.x)

                            else
                                round (start.y - point.y)
                    in
                    { arrangement = setSizes layout (resize one.most layout one.border by one.sizes) arrangement
                    , drag = Just { one | start = Just start }
                    , cmd = Cmd.none
                    , isDone = False
                    }

                Nothing ->
                    { arrangement = arrangement, drag = Nothing, cmd = Cmd.none, isDone = False }

        Drop ->
            { arrangement = arrangement, drag = Nothing, cmd = Cmd.none, isDone = drag /= Nothing }

        Step border by ->
            { arrangement = setSizes layout (resize Nothing layout border by sizes) arrangement, drag = Nothing, cmd = Cmd.none, isDone = True }


{-| Every pane keeps a least size. In the Large layout, the border over the messages leaves the summary as it is, and the one
over the summary takes from the messages.
-}
resize : Maybe { width : Float, height : Float } -> Layout -> Border -> Int -> Sizes -> Sizes
resize most layout border by sizes =
    let
        limit part get value =
            most |> Maybe.map (\all -> min (floor (part * get all)) value) |> Maybe.withDefault value
    in
    case border of
        Beside ->
            { sizes | width = max least.width (limit 0.7 .width (sizes.width + by)) }

        OverMessages ->
            { sizes | messages = max least.messages (limit 0.4 .height (sizes.messages + by)) }

        OverSummary ->
            let
                summary =
                    max least.summary (limit 0.5 .height (sizes.summary + by))
            in
            if layout == Large then
                { sizes | summary = summary, messages = max least.messages (sizes.messages + sizes.summary - summary) }

            else
                { sizes | summary = summary }


least : Sizes
least =
    { width = 210, messages = 110, summary = 90 }


{-| For the element that has the panes.
-}
attributes : Layout -> Arrangement -> List (Attribute msg)
attributes layout arrangement =
    let
        { width, messages, summary } =
            sizesOf layout arrangement

        size ( name, value ) =
            "--" ++ name ++ "-size: " ++ String.fromInt value ++ "px; "
    in
    [ class "layout"
    , class
        (if layout == Large then
            "layout-large"

         else
            "layout-medium"
        )
    , attribute "style" ([ ( "width", width ), ( "messages", messages ), ( "summary", summary ) ] |> List.map size |> String.concat)
    ]


viewBorder : Layout -> Arrangement -> Border -> Html Msg
viewBorder layout arrangement border =
    let
        sizes =
            sizesOf layout arrangement

        { place, name, size, orientation, cursor, keys } =
            case border of
                Beside ->
                    { place = "layout-beside", name = "Border of the command pane", size = sizes.width, orientation = "vertical", cursor = "cursor-col-resize", keys = ( "ArrowRight", "ArrowLeft" ) }

                OverMessages ->
                    { place = "layout-over-messages", name = "Border of the messages", size = sizes.messages, orientation = "horizontal", cursor = "cursor-row-resize", keys = ( "ArrowUp", "ArrowDown" ) }

                OverSummary ->
                    { place = "layout-over-summary", name = "Border of the summary", size = sizes.summary, orientation = "horizontal", cursor = "cursor-row-resize", keys = ( "ArrowUp", "ArrowDown" ) }

        step key =
            if key == Tuple.first keys then
                Decode.succeed 20

            else if key == Tuple.second keys then
                Decode.succeed -20

            else
                Decode.fail "another key"
    in
    div
        ([ class "layout-border max-md:hidden bg-base-300 hover:bg-primary focus-visible:bg-primary outline-none"
         , class place
         , class cursor
         , tabindex 0
         , attribute "role" "separator"
         , attribute "aria-orientation" orientation
         , attribute "aria-label" name
         , attribute "aria-valuenow" (String.fromInt size)
         , custom "keydown" (Decode.field "key" Decode.string |> Decode.andThen step |> Decode.map (\by -> { message = Step border by, stopPropagation = True, preventDefault = True }))
         ]
            ++ Drag.handle { start = Take border, move = Move, end = Drop, cancel = Drop }
        )
        []


viewCover : Maybe Drag -> Html Msg
viewCover drag =
    case drag of
        Just { border } ->
            Drag.cover
                { move = Move
                , end = Drop
                , cancel = Drop
                , cursor =
                    if border == Beside then
                        "cursor-col-resize"

                    else
                        "cursor-row-resize"
                }

        Nothing ->
            text ""



-- STORAGE


names : List ( String, Layout )
names =
    [ ( "large", Large ), ( "medium", Medium ), ( "small", Small ) ]


encode : Arrangement -> Encode.Value
encode { chosen, toolbar, large, medium } =
    let
        sizes one =
            Encode.object [ ( "width", Encode.int one.width ), ( "messages", Encode.int one.messages ), ( "summary", Encode.int one.summary ) ]
    in
    Encode.object
        [ ( "chosen", names |> List.filter (Tuple.second >> Just >> (==) chosen) |> List.head |> Maybe.map (Tuple.first >> Encode.string) |> Maybe.withDefault Encode.null )
        , ( "toolbar", Encode.bool toolbar )
        , ( "large", sizes large )
        , ( "medium", sizes medium )
        ]


decoder : Decoder Arrangement
decoder =
    let
        size name =
            Decode.field name Decode.int |> Decode.map (clamp 90 4000)

        sizes =
            Decode.map3 Sizes (size "width") (size "messages") (size "summary")

        layout =
            Decode.string |> Decode.map (\wanted -> names |> List.filter (Tuple.first >> (==) wanted) |> List.head |> Maybe.map Tuple.second)
    in
    Decode.map4 Arrangement
        (Decode.field "chosen" (Decode.nullable layout |> Decode.map (Maybe.andThen Basics.identity)))
        (Decode.field "toolbar" Decode.bool)
        (Decode.field "large" sizes)
        (Decode.field "medium" sizes)
