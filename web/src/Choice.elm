module Choice exposing (Choice, all, decoder, encode, flip, has, invert, none)

{-| Some of a list of things that can grow: when everything is chosen, what comes later is too.
-}

import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode


type Choice a
    = Only (List a)
    | AllBut (List a)


all : Choice a
all =
    AllBut []


none : Choice a
none =
    Only []


has : a -> Choice a -> Bool
has item choice =
    case choice of
        Only items ->
            List.member item items

        AllBut items ->
            not (List.member item items)


flip : a -> Choice a -> Choice a
flip item choice =
    let
        change items =
            if List.member item items then
                List.filter ((/=) item) items

            else
                item :: items
    in
    case choice of
        Only items ->
            Only (change items)

        AllBut items ->
            AllBut (change items)


invert : Choice a -> Choice a
invert choice =
    case choice of
        Only items ->
            AllBut items

        AllBut items ->
            Only items


encode : (a -> Encode.Value) -> Choice a -> Encode.Value
encode item choice =
    case choice of
        Only items ->
            Encode.object [ ( "only", Encode.list item items ) ]

        AllBut items ->
            Encode.object [ ( "allBut", Encode.list item items ) ]


decoder : Decoder a -> Decoder (Choice a)
decoder item =
    Decode.oneOf
        [ Decode.map Only (Decode.field "only" (Decode.list item))
        , Decode.map AllBut (Decode.field "allBut" (Decode.list item))
        ]
