port module Bridge exposing (Error, RequestId, first, loadTurn, next, responses, saveSettings)

{-| Calls to the host and to the engine, through web/js/bridge.js.

Each request has a number, and its answer has the same one: an answer to an old
request can be ignored.

-}

import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Turn exposing (Turn)


port request : Encode.Value -> Cmd msg


{-| No answer: when it fails, the player has nothing to do.
-}
port saveSettings : Encode.Value -> Cmd msg


port response : (Decode.Value -> msg) -> Sub msg


type RequestId
    = RequestId Int


type alias Error =
    { code : String
    , message : String
    }


first : RequestId
first =
    RequestId 0


next : RequestId -> RequestId
next (RequestId id) =
    RequestId (id + 1)


loadTurn : RequestId -> Cmd msg
loadTurn (RequestId id) =
    request
        (Encode.object
            [ ( "id", Encode.int id )
            , ( "call", Encode.string "loadTurn" )
            ]
        )


responses : (RequestId -> Result Error Turn -> msg) -> (String -> msg) -> Sub msg
responses toMsg invalid =
    response
        (\value ->
            case Decode.decodeValue (answer Turn.decoder) value of
                Ok ( id, result ) ->
                    toMsg id result

                Err error ->
                    invalid (Decode.errorToString error)
        )


answer : Decoder a -> Decoder ( RequestId, Result Error a )
answer value =
    Decode.map2 Tuple.pair
        (Decode.field "id" (Decode.map RequestId Decode.int))
        (Decode.field "ok" Decode.bool
            |> Decode.andThen
                (\ok ->
                    if ok then
                        Decode.map Ok (Decode.field "value" value)

                    else
                        Decode.map2 Error
                            (Decode.at [ "error", "code" ] Decode.string)
                            (Decode.at [ "error", "message" ] Decode.string)
                            |> Decode.map Err
                )
        )
