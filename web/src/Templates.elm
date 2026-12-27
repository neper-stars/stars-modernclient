module Templates exposing (Editor, Msg(..), Template, Templates, all, decoder, edit, encode, init, order, update, view)

{-| Production templates: automatic orders that the player gives to a queue in one click (ZipProdDlg in produceui.c of the
original).

The first one is also what new colonies get: it comes with the turn, and changes with an order. The others are only for the
player.

-}

import Dialog
import Dict exposing (Dict)
import Format
import Html exposing (Html, button, div, h3, input, label, li, p, text, ul)
import Html.Attributes exposing (checked, class, disabled, name, type_)
import Html.Events exposing (onClick)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Order exposing (Order)
import Rename
import Turn exposing (Colonies, QueueItem)


type alias Template =
    { name : String
    , items : List QueueItem
    , leftovers : Bool
    }


{-| Those of the player, by slot. The first slot, for the one of the turn, is 0.
-}
type Templates
    = Templates (Dict Int Template)


init : Templates
init =
    Templates Dict.empty


withDefault : Colonies -> Templates -> Dict Int Template
withDefault colonies (Templates templates) =
    Dict.insert 0 { name = "<Default>", items = colonies.items, leftovers = colonies.researchGetsLeftovers } templates


slots : List Int
slots =
    List.range 0 3


all : Colonies -> Templates -> List Template
all colonies templates =
    withDefault colonies templates |> Dict.values


encode : Templates -> Encode.Value
encode (Templates templates) =
    Dict.toList templates
        |> Encode.list
            (\( slot, template ) ->
                Encode.object
                    [ ( "slot", Encode.int slot )
                    , ( "name", Encode.string template.name )
                    , ( "items", Encode.list Turn.encodeQueueItem template.items )
                    , ( "leftovers", Encode.bool template.leftovers )
                    ]
            )


decoder : Decoder Templates
decoder =
    Decode.map2 Tuple.pair
        (Decode.field "slot" Decode.int)
        (Decode.map3 Template
            (Decode.field "name" Decode.string)
            (Decode.field "items" (Decode.list Turn.queueItem))
            (Decode.field "leftovers" Decode.bool)
        )
        |> Decode.list
        |> Decode.map (Dict.fromList >> Templates)



-- EDITOR


{-| `naming` is the new name while the player types it, and tells if the queue is imported after that.
-}
type alias Editor =
    { templates : Dict Int Template
    , mostItems : Int
    , slot : Int
    , naming : Maybe { name : String, imports : Bool }
    }


type Msg
    = Choose Int
    | Import
    | Delete
    | Rename
    | ChangeName String
    | AcceptName
    | CancelName


edit : Colonies -> Templates -> Editor
edit colonies templates =
    { templates = withDefault colonies templates, mostItems = colonies.mostItems, slot = 0, naming = Nothing }


{-| Once the player accepts: the templates to keep, and the order when what new colonies get is not the same.
-}
order : Colonies -> Editor -> ( Templates, List Order )
order colonies { templates } =
    ( Templates (Dict.remove 0 templates)
    , case Dict.get 0 templates of
        Just { items, leftovers } ->
            if items == colonies.items && leftovers == colonies.researchGetsLeftovers then
                []

            else
                [ Order.ChangeColonies { researchGetsLeftovers = leftovers, items = items } ]

        Nothing ->
            []
    )


chosen : Editor -> Maybe Template
chosen { templates, slot } =
    Dict.get slot templates


{-| An import takes the automatic orders of this queue. The first template keeps its name.
-}
update : { queue | items : List QueueItem, leftovers : Bool } -> Msg -> Editor -> Editor
update queue msg editor =
    let
        name =
            chosen editor |> Maybe.map .name |> Maybe.withDefault ("Custom #" ++ String.fromInt editor.slot)

        set template =
            { editor | naming = Nothing, templates = Dict.insert editor.slot template editor.templates }

        imported newName =
            set { name = newName, items = List.filter .auto queue.items |> List.take editor.mostItems, leftovers = queue.leftovers }
    in
    case msg of
        Choose slot ->
            { editor | slot = slot }

        Import ->
            if editor.slot == 0 then
                imported name

            else
                { editor | naming = Just { name = name, imports = True } }

        Delete ->
            if editor.slot == 0 then
                editor

            else
                { editor | templates = Dict.remove editor.slot editor.templates }

        Rename ->
            { editor | naming = Just { name = name, imports = False } }

        ChangeName new ->
            { editor | naming = Maybe.map (\naming -> { naming | name = new }) editor.naming }

        AcceptName ->
            case ( editor.naming, chosen editor ) of
                ( Just naming, former ) ->
                    if naming.imports then
                        imported (String.trim naming.name)

                    else
                        former |> Maybe.map (\template -> set { template | name = String.trim naming.name }) |> Maybe.withDefault editor

                ( Nothing, _ ) ->
                    editor

        CancelName ->
            { editor | naming = Nothing }


{-| `nameOf` is the name of a product.
-}
type alias Config msg =
    { change : Msg -> msg
    , ok : msg
    , cancel : msg
    , nameOf : QueueItem -> String
    }


view : Config msg -> Editor -> Html msg
view config editor =
    case editor.naming of
        Just naming ->
            Rename.view
                { title = "Rename Production Template"
                , change = ChangeName >> config.change
                , ok = config.change AcceptName
                , cancel = config.change CancelName
                }
                naming.name

        Nothing ->
            viewEditor config editor


viewEditor : Config msg -> Editor -> Html msg
viewEditor { change, ok, cancel, nameOf } editor =
    let
        slotName slot =
            Dict.get slot editor.templates |> Maybe.map .name |> Maybe.withDefault ("<Unused " ++ String.fromInt (slot + 1) ++ ">")

        viewSlot slot =
            label [ class "flex gap-2 items-center cursor-pointer" ]
                [ input [ type_ "radio", name "template", class "radio radio-sm", checked (slot == editor.slot), onClick (change (Choose slot)) ] []
                , text (slotName slot)
                ]

        command title useless msg =
            button [ type_ "button", class "btn btn-sm", disabled useless, onClick (change msg) ] [ text title ]

        fixed =
            editor.slot == 0 || chosen editor == Nothing

        items =
            chosen editor |> Maybe.map .items |> Maybe.withDefault []
    in
    Dialog.view { title = "Customize Production Templates", cancel = cancel }
        [ div [ class "grid gap-4 sm:grid-cols-2" ]
            [ div [ class "flex flex-col gap-2" ]
                [ h3 [ class "font-bold opacity-70" ] [ text "Custom Orders" ]
                , div [ class "flex flex-col gap-1" ] (List.map viewSlot slots)
                , div [ class "flex gap-2" ] [ command "Import" False Import, command "Delete" fixed Delete, command "Rename" fixed Rename ]
                ]
            , div [ class "flex flex-col gap-2" ]
                [ ul [ class "bg-base-100 h-40 overflow-y-auto p-2" ]
                    (if List.isEmpty items then
                        [ li [] [ text "<No Auto Build Orders>" ] ]

                     else
                        List.map (\item -> li [] [ text (Format.production { name = nameOf item, auto = item.auto, count = item.count }) ]) items
                    )
                , case chosen editor of
                    Just { leftovers } ->
                        p [] [ text (Format.leftovers leftovers) ]

                    Nothing ->
                        text ""
                ]
            ]
        , Dialog.buttons { ok = Just ok, cancel = cancel }
        ]
