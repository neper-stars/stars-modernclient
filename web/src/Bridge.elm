port module Bridge exposing (Answer(..), Error, RequestId, draw, first, loadTurn, next, ownKeys, plot, preview, print, responses, saveDraft, saveSettings, submit)

{-| Calls to the host and to the engine, through web/js/bridge.js.

Each request has a number, and its answer has the same one: an answer to an old
request can be ignored.

-}

import Draft exposing (Draft)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Order exposing (Order, RouteOrder)
import Turn exposing (Blueprint, Changes, Design, Turn)


port request : Encode.Value -> Cmd msg


{-| No answer: when it fails, the player has nothing to do.
-}
port saveSettings : Encode.Value -> Cmd msg


{-| The browser does nothing with these keys, that the interface uses: Browser.Events cannot stop it.
-}
port ownKeys : List { key : String, ctrl : Bool } -> Cmd msg


{-| The page, whose style only leaves the map.
-}
port print : () -> Cmd msg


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


{-| Of the call with the same name. A draft that cannot be read is an error, but the turn is there.
-}
type Answer
    = Loaded { turn : Turn, draft : Result String Draft }
    | Previewed Changes
    | Plotted RouteOrder
    | Drawn Design
    | Saved
    | Submitted


loadTurn : RequestId -> Cmd msg
loadTurn id =
    call id "loadTurn" []


{-| What these orders change in the turn that was loaded.
-}
preview : RequestId -> List Order -> Cmd msg
preview id orders =
    call id "preview" [ ( "orders", Encode.list Order.encode orders ) ]


{-| The route with the best warp for one of its legs, after these orders.
-}
plot : RequestId -> List Order -> RouteOrder -> { leg : Int, hurry : Bool } -> Cmd msg
plot id orders route { leg, hurry } =
    call id "plot" [ ( "orders", Encode.list Order.encode orders ), ( "route", Order.encodeRoute route ), ( "leg", Encode.int leg ), ( "hurry", Encode.bool hurry ) ]


{-| What a ship or a starbase would be able to do, finished or not.
-}
draw : RequestId -> Blueprint -> Cmd msg
draw id plan =
    call id "design" [ ( "blueprint", Encode.object (Turn.encodeBlueprint plan) ) ]


{-| In this browser, until the submission.
-}
saveDraft : RequestId -> Draft -> Cmd msg
saveDraft id draft =
    call id "saveDraft" [ ( "draft", Draft.encode draft ) ]


{-| `replace` is for orders that were already submitted. Without it, the error has the code "submitted".
-}
submit : RequestId -> { replace : Bool } -> List Order -> Cmd msg
submit id { replace } orders =
    call id "submit" [ ( "submission", Order.submission orders ), ( "replace", Encode.bool replace ) ]


call : RequestId -> String -> List ( String, Encode.Value ) -> Cmd msg
call (RequestId id) name arguments =
    request (Encode.object (( "id", Encode.int id ) :: ( "call", Encode.string name ) :: arguments))


responses : (RequestId -> Result Error Answer -> msg) -> (String -> msg) -> Sub msg
responses toMsg invalid =
    response
        (\value ->
            case Decode.decodeValue answer value of
                Ok ( id, result ) ->
                    toMsg id result

                Err error ->
                    invalid (Decode.errorToString error)
        )


answer : Decoder ( RequestId, Result Error Answer )
answer =
    Decode.map2 Tuple.pair
        (Decode.field "id" (Decode.map RequestId Decode.int))
        (Decode.field "ok" Decode.bool
            |> Decode.andThen
                (\ok ->
                    if ok then
                        Decode.field "call" Decode.string
                            |> Decode.andThen (\name -> Decode.field "value" (answerTo name))
                            |> Decode.map Ok

                    else
                        Decode.map2 Error
                            (Decode.at [ "error", "code" ] Decode.string)
                            (Decode.at [ "error", "message" ] Decode.string)
                            |> Decode.map Err
                )
        )


answerTo : String -> Decoder Answer
answerTo name =
    case name of
        "loadTurn" ->
            Decode.map2 (\turn draft -> Loaded { turn = turn, draft = draft })
                (Decode.field "turn" Turn.decoder)
                (Decode.field "draft"
                    (Decode.nullable Decode.value
                        |> Decode.map
                            (Maybe.map (Decode.decodeValue Draft.decoder >> Result.mapError Decode.errorToString)
                                >> Maybe.withDefault (Ok Draft.empty)
                            )
                    )
                )

        "preview" ->
            Decode.map Previewed Turn.changes

        "plot" ->
            Decode.map Plotted Order.routeOrder

        "design" ->
            Decode.map Drawn Turn.design

        "saveDraft" ->
            Decode.succeed Saved

        "submit" ->
            Decode.succeed Submitted

        _ ->
            Decode.fail ("Unknown call: " ++ name)
