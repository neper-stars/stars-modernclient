module Lobby.Races exposing (add, addAndChoose, build, check, choose, chosen, delete, download, list, read, setReady, template)

{-| Races: what app\_races.go of astrum does.
-}

import Base64
import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Lobby.Api as Api exposing (Access, Done(..), Problem(..), Reply)
import Lobby.Json as Json exposing (with)
import Task exposing (Task)


type alias Race =
    { id : String
    , user : String
    , singular : String
    , plural : String
    }


list : Access -> Reply
list access =
    Api.get access (mine access []) (D.nullable (D.list race))
        |> Task.map (Maybe.withDefault [] >> E.list encode >> Answer)


{-| Keep a race file, in base 64, among the races of the player.
-}
add : String -> Access -> Reply
add data access =
    create data access |> Task.map (encode >> Answer)


addAndChoose : String -> String -> Access -> Reply
addAndChoose sessionId data access =
    create data access |> Task.andThen (\{ id } -> choose { sessionId = sessionId, raceId = id } access)


create : String -> Access -> Task Problem Race
create data access =
    Api.post access (mine access []) (Just (E.object [ ( "data", E.string data ) ])) race


delete : String -> Access -> Reply
delete id access =
    Api.delete access (mine access [ id ]) |> Task.map (\() -> Answer E.null)


download : String -> Access -> Reply
download id access =
    Api.get access (mine access [ id ]) (Json.text "data")
        |> Task.andThen
            (\data ->
                case Base64.toBytes data of
                    Just content ->
                        Task.succeed (Save ("race_" ++ id ++ ".r1") content)

                    Nothing ->
                        Task.fail (Other "failed to decode race data")
            )



-- RACE BUILDER


{-| The advantage points and the problems of a race. The engine has the rules, and reads the race as astrum sends it.
-}
check : D.Value -> Access -> Reply
check config _ =
    Task.succeed (Compute { name = "check", argument = config } answer)


template : String -> Access -> Reply
template name _ =
    Task.succeed (Compute { name = "template", argument = E.string name } answer)


{-| With what a race was made, from its file.
-}
read : String -> Access -> Reply
read id access =
    Api.get access (mine access [ id ]) (Json.text "data")
        |> Task.map (\data -> Compute { name = "read", argument = E.string data } answer)


{-| Keep a new race, and enter a session with it if there is one.
-}
build : { config : D.Value, sessionId : Maybe String } -> Access -> Reply
build { config, sessionId } access =
    let
        keep file =
            case ( D.decodeValue D.string file, sessionId ) of
                ( Err error, _ ) ->
                    Task.fail (Other (D.errorToString error))

                ( Ok data, Nothing ) ->
                    add data access

                ( Ok data, Just session ) ->
                    create data access
                        |> Task.andThen
                            (\made ->
                                choose { sessionId = session, raceId = made.id } access
                                    |> Task.mapError
                                        (\problem ->
                                            Other ("race created but failed to set for session: " ++ Api.problemText problem)
                                        )
                                    |> Task.map (\_ -> Answer (encode made))
                            )
    in
    Task.succeed (Compute { name = "make", argument = config } keep)


answer : D.Value -> Reply
answer value =
    Task.succeed (Answer value)



-- IN A SESSION


{-| The race with which the player enters a session.
-}
choose : { sessionId : String, raceId : String } -> Access -> Reply
choose { sessionId, raceId } access =
    Api.post access (inSession sessionId []) (Just (E.object [ ( "race_id", E.string raceId ) ])) (D.succeed ())
        |> Task.map (\() -> Answer E.null)


chosen : String -> Access -> Reply
chosen sessionId access =
    Api.get access (inSession sessionId []) (raceOf sessionId)
        |> Task.map (Maybe.map encode >> Maybe.withDefault E.null >> Answer)


setReady : { sessionId : String, ready : Bool } -> Access -> Reply
setReady { sessionId, ready } access =
    let
        tell =
            Api.put access (inSession sessionId [ "ready" ]) (Just (E.bool ready)) (D.succeed ())
                |> Task.map (\() -> Answer E.null)
    in
    if ready then
        Api.get access (inSession sessionId []) (raceOf sessionId)
            |> Task.andThen
                (\found ->
                    if found == Nothing then
                        Task.fail (Other "no race selected - please select a race first")

                    else
                        tell
                )

    else
        tell


{-| Nothing as long as the player did not choose one.
-}
raceOf : String -> Decoder (Maybe Race)
raceOf _ =
    Json.text "id"
        |> D.andThen
            (\id ->
                if String.isEmpty id then
                    D.succeed Nothing

                else
                    D.map Just race
            )


mine : Access -> List String -> String
mine { user } rest =
    Api.at ([ "user_profiles", user.id, "races" ] ++ rest)


inSession : String -> List String -> String
inSession id rest =
    Api.at ([ "sessions", id, "player_race" ] ++ rest)


race : Decoder Race
race =
    D.succeed Race
        |> with (D.field "id" D.string)
        |> with (Json.text "user_id")
        |> with (Json.text "name_singular")
        |> with (Json.text "name_plural")


encode : Race -> E.Value
encode { id, user, singular, plural } =
    E.object
        [ ( "id", E.string id )
        , ( "userId", E.string user )
        , ( "nameSingular", E.string singular )
        , ( "namePlural", E.string plural )
        ]
