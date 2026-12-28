module Lobby.Api exposing
    ( Access
    , Done(..)
    , Problem(..)
    , Reply
    , User
    , at
    , authenticate
    , bytes
    , delete
    , get
    , post
    , postPublic
    , problemText
    , put
    , renew
    )

{-| The HTTP API of neper.
-}

import Bytes exposing (Bytes)
import Http
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Task exposing (Task)
import Url


type alias User =
    { id : String
    , nickname : String
    }


{-| What a call needs, for a player who signed in. base: address of the API, without a / at the end.
-}
type alias Access =
    { base : String
    , token : String
    , user : User
    }


type Problem
    = Unreachable
    | Status Int String -- status of the answer, and what the server says
    | Other String


{-| What becomes of a question of the interface.
-}
type Done
    = Answer E.Value
    | Save String Bytes -- a file for the player: name, content
    | NewKey String -- the API key of the player changed
    | Listen String -- to the notifications, with this token
    | Compute { name : String, argument : E.Value } (D.Value -> Reply) -- in the engine, then what to do with its answer
    | Notify { title : String, body : String } -- show it on the desktop


type alias Reply =
    Task Problem Done


{-| The texts of astrum.
-}
problemText : Problem -> String
problemText problem =
    case problem of
        Unreachable ->
            "The server cannot be reached"

        Status status "" ->
            "HTTP " ++ String.fromInt status

        Status status message ->
            "API error " ++ String.fromInt status ++ ": " ++ message

        Other message ->
            message


{-| A path, whose parts can be anything.
-}
at : List String -> String
at parts =
    String.concat (List.map (\part -> "/" ++ Url.percentEncode part) parts)


get : Access -> String -> Decoder a -> Task Problem a
get access path decoder =
    send "GET" access path Http.emptyBody (answerOf decoder)


{-| Without a body, there is Nothing to send.
-}
post : Access -> String -> Maybe E.Value -> Decoder a -> Task Problem a
post access path body decoder =
    send "POST" access path (bodyOf body) (answerOf decoder)


put : Access -> String -> Maybe E.Value -> Decoder a -> Task Problem a
put access path body decoder =
    send "PUT" access path (bodyOf body) (answerOf decoder)


delete : Access -> String -> Task Problem ()
delete access path =
    send "DELETE" access path Http.emptyBody (answerOf (D.succeed ()))


bytes : Access -> String -> Task Problem Bytes
bytes access path =
    -- The server tells its problems as JSON, but this answer is only read as bytes
    send "GET" access path Http.emptyBody (Http.bytesResolver (resolve Ok (\_ -> "")))


postPublic : String -> String -> E.Value -> Decoder a -> Task Problem a
postPublic base path body decoder =
    request "POST" [] (base ++ path) (Http.jsonBody body) (answerOf decoder)


authenticate : String -> { nickname : String, apikey : String } -> Task Problem String
authenticate base { nickname, apikey } =
    postPublic base "/auth/authenticate" (E.object [ ( "nickname", E.string nickname ), ( "apikey", E.string apikey ) ]) D.string


{-| Another token, while the last one is valid.
-}
renew : String -> String -> Task Problem String
renew base token =
    request "POST" [ authorization token ] (base ++ "/auth/refresh_token") Http.emptyBody (answerOf D.string)


send : String -> Access -> String -> Http.Body -> Http.Resolver Problem a -> Task Problem a
send method access path =
    request method [ authorization access.token ] (access.base ++ path)


authorization : String -> Http.Header
authorization token =
    Http.header "Authorization" ("Bearer " ++ token)


request : String -> List Http.Header -> String -> Http.Body -> Http.Resolver Problem a -> Task Problem a
request method headers url body resolver =
    Http.task
        { method = method
        , headers = Http.header "Accept" "application/json" :: headers
        , url = url
        , body = body
        , resolver = resolver
        , timeout = Just 60000
        }


bodyOf : Maybe E.Value -> Http.Body
bodyOf =
    Maybe.map Http.jsonBody >> Maybe.withDefault Http.emptyBody


{-| Some answers are empty: they are read as null.
-}
answerOf : Decoder a -> Http.Resolver Problem a
answerOf decoder =
    let
        read text =
            D.decodeString decoder
                (if String.isEmpty (String.trim text) then
                    "null"

                 else
                    text
                )
                |> Result.mapError (D.errorToString >> Other)

        message =
            D.decodeString (D.field "message" D.string) >> Result.withDefault ""
    in
    Http.stringResolver (resolve read message)


resolve : (body -> Result Problem a) -> (body -> String) -> Http.Response body -> Result Problem a
resolve read message response =
    case response of
        Http.BadUrl_ url ->
            Err (Other ("bad address: " ++ url))

        Http.Timeout_ ->
            Err Unreachable

        Http.NetworkError_ ->
            Err Unreachable

        Http.BadStatus_ { statusCode } body ->
            Err (Status statusCode (message body))

        Http.GoodStatus_ _ body ->
            read body
