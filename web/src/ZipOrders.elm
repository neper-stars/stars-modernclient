module ZipOrders exposing (Editor, ZipOrder, ZipOrders, accept, all, decoder, edit, encode, init, nameOf, update, view)

{-| Transport orders that the player keeps under a name, for the fleets of all their games (ZipOrderDlg in ship2ui.c of the
original).
-}

import Dict exposing (Dict)
import Html exposing (Html, div, span, text)
import Html.Attributes exposing (class)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Orders
import Pane
import Slots
import Turn exposing (CargoKind(..), TransportOrder)


type alias ZipOrder =
    { name : String
    , orders : List TransportOrder
    }


type ZipOrders
    = ZipOrders (Dict Int ZipOrder)


init : ZipOrders
init =
    ZipOrders Dict.empty


all : ZipOrders -> List ZipOrder
all (ZipOrders zips) =
    Dict.values zips


{-| Of the first one that has the same orders.
-}
nameOf : ZipOrders -> List TransportOrder -> Maybe String
nameOf zips orders =
    all zips |> List.filter (.orders >> (==) orders) |> List.head |> Maybe.map .name


encode : ZipOrders -> Encode.Value
encode (ZipOrders zips) =
    Dict.toList zips
        |> Encode.list
            (\( slot, zip ) ->
                Encode.object [ ( "slot", Encode.int slot ), ( "name", Encode.string zip.name ), ( "orders", Encode.list Turn.encodeTransport zip.orders ) ]
            )


decoder : Decoder ZipOrders
decoder =
    Decode.map3 (\slot name orders -> ( slot, { name = name, orders = orders } ))
        (Decode.field "slot" Decode.int)
        (Decode.field "name" Decode.string)
        (Decode.field "orders" (Decode.list Turn.transportOrder))
        |> Decode.list
        |> Decode.map (Dict.fromList >> ZipOrders)



-- EDITOR


{-| `orders` are those of the waypoint, that can be imported.
-}
type alias Editor =
    { slots : Slots.Editor ZipOrder
    , orders : List TransportOrder
    }


edit : List TransportOrder -> ZipOrders -> Editor
edit orders (ZipOrders zips) =
    { slots = Slots.edit zips, orders = orders }


accept : Editor -> ZipOrders
accept { slots } =
    ZipOrders slots.entries


update : Slots.Msg -> Editor -> Editor
update msg editor =
    { editor | slots = Slots.update { fixed = [], import_ = \name -> { name = name, orders = editor.orders } } msg editor.slots }


view : { change : Slots.Msg -> msg, ok : msg, cancel : msg } -> Editor -> Html msg
view { change, ok, cancel } editor =
    Slots.view
        { title = "Customize Zip Orders"
        , renameTitle = "Rename Zip Order"
        , fixed = []
        , content = viewZipOrder
        , change = change
        , ok = ok
        , cancel = cancel
        }
        editor.slots


viewZipOrder : Maybe ZipOrder -> List (Html msg)
viewZipOrder zip =
    let
        line orders cargo =
            div [ class "flex gap-2" ]
                [ span [ class "w-24 shrink-0", class (Pane.mineralText cargo) ] [ text (Orders.cargoName cargo) ]
                , span [] [ text (orders |> List.filter (.cargo >> (==) cargo) |> List.head |> Maybe.map Orders.transportOrder |> Maybe.withDefault "(no action)") ]
                ]
    in
    case zip of
        Just { orders } ->
            List.map (line orders) [ Ironium, Boranium, Germanium, Colonists, Fuel ]

        Nothing ->
            [ text "Empty Custom Slot" ]
