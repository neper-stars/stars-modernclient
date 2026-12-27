module Templates exposing (Editor, Template, Templates, all, decoder, edit, encode, init, order, update, view)

{-| Production templates: automatic orders that the player gives to a queue in one click (ZipProdDlg in produceui.c of the
original).

The first one is also what new colonies get: it comes with the turn, and changes with an order. The others are only for the
player.

-}

import Dict exposing (Dict)
import Format
import Html exposing (Html, li, p, text, ul)
import Html.Attributes exposing (class)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Order exposing (Order)
import Slots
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


type alias Editor =
    { slots : Slots.Editor Template
    , mostItems : Int
    }


edit : Colonies -> Templates -> Editor
edit colonies templates =
    { slots = Slots.edit (withDefault colonies templates), mostItems = colonies.mostItems }


{-| Once the player accepts: the templates to keep, and the order when what new colonies get is not the same.
-}
order : Colonies -> Editor -> ( Templates, List Order )
order colonies { slots } =
    ( Templates (Dict.remove 0 slots.entries)
    , case Dict.get 0 slots.entries of
        Just { items, leftovers } ->
            if items == colonies.items && leftovers == colonies.researchGetsLeftovers then
                []

            else
                [ Order.ChangeColonies { researchGetsLeftovers = leftovers, items = items } ]

        Nothing ->
            []
    )


{-| The first template keeps its name.
-}
fixed : List Int
fixed =
    [ 0 ]


{-| An import takes the automatic orders of this queue.
-}
update : { queue | items : List QueueItem, leftovers : Bool } -> Slots.Msg -> Editor -> Editor
update queue msg editor =
    let
        import_ name =
            { name = name, items = List.filter .auto queue.items |> List.take editor.mostItems, leftovers = queue.leftovers }
    in
    { editor | slots = Slots.update { fixed = fixed, import_ = import_ } msg editor.slots }


{-| `nameOf` is the name of a product.
-}
view : { change : Slots.Msg -> msg, ok : msg, cancel : msg, nameOf : QueueItem -> String } -> Editor -> Html msg
view { change, ok, cancel, nameOf } editor =
    Slots.view
        { title = "Customize Production Templates"
        , renameTitle = "Rename Production Template"
        , fixed = fixed
        , content = viewTemplate nameOf
        , change = change
        , ok = ok
        , cancel = cancel
        }
        editor.slots


viewTemplate : (QueueItem -> String) -> Maybe Template -> List (Html msg)
viewTemplate nameOf template =
    let
        items =
            template |> Maybe.map .items |> Maybe.withDefault []
    in
    [ ul [ class "bg-base-100 h-40 overflow-y-auto p-2" ]
        (if List.isEmpty items then
            [ li [] [ text "<No Auto Build Orders>" ] ]

         else
            List.map (\item -> li [] [ text (Format.production { name = nameOf item, auto = item.auto, count = item.count }) ]) items
        )
    , template |> Maybe.map (\{ leftovers } -> p [] [ text (Format.leftovers leftovers) ]) |> Maybe.withDefault (text "")
    ]
