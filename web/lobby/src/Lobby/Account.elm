module Lobby.Account exposing
    ( Player
    , Registered
    , approve
    , changeApikey
    , connected
    , createUser
    , deleteUser
    , pendingRegistrations
    , profiles
    , register
    , registered
    , reject
    , resetApikey
    , signIn
    )

{-| Signing in, and the users: what app\_auth.go and app\_users.go of astrum do.
-}

import Json.Decode as D exposing (Decoder)
import Json.Encode as E
import Lobby.Api as Api exposing (Access, Done(..), Problem, Reply, User)
import Lobby.Json as Json exposing (with)
import Task exposing (Task)


type alias Player =
    { user : User
    , isManager : Bool
    , token : String
    }


type alias Registered =
    { userId : String
    , nickname : String
    , pending : Bool
    , apikey : String
    }


signIn : String -> { nickname : String, apikey : String } -> Task Problem Player
signIn base credentials =
    Api.authenticate base credentials
        |> Task.andThen
            (\token ->
                let
                    access =
                        { base = base, token = token, user = { id = "", nickname = "" } }

                    user =
                        D.field "user" (D.map2 User (D.field "id" D.string) (D.field "nickname" D.string))
                in
                Api.get access "/auth/userinfo" user
                    |> Task.andThen
                        (\found ->
                            Api.get access (Api.at [ "user_profiles", found.id ]) (Json.flag "is_manager")
                                |> Task.onError (\_ -> Task.succeed False)
                                |> Task.map (\isManager -> Player found isManager token)
                        )
            )


{-| Without the serial key: it is only for the original Stars!
-}
connected : Player -> E.Value
connected { user, isManager } =
    E.object
        [ ( "username", E.string user.nickname )
        , ( "userId", E.string user.id )
        , ( "isManager", E.bool isManager )
        ]


register : String -> { nickname : String, email : String, message : String } -> Task Problem Registered
register base { nickname, email, message } =
    let
        body =
            Json.sent
                [ ( "nickname", Just (E.string nickname) )
                , ( "email", Just (E.string email) )
                , ( "message"
                  , if String.isEmpty message then
                        Nothing

                    else
                        Just (E.string message)
                  )
                ]
    in
    D.map4 Registered
        (Json.text "user_id")
        (Json.text "nickname")
        (Json.flag "pending")
        (Json.text "apikey")
        |> Api.postPublic base "/auth/register" body


{-| astrum keeps the API key in the keyring of the system. In a browser only the player can: they must see it.
-}
registered : Registered -> E.Value
registered { userId, nickname, pending, apikey } =
    E.object
        [ ( "userId", E.string userId )
        , ( "nickname", E.string nickname )
        , ( "pending", E.bool pending )
        , ( "apikey", E.string apikey )
        ]


changeApikey : Access -> Reply
changeApikey access =
    newApikey access access.user.id |> Task.map NewKey


resetApikey : String -> Access -> Reply
resetApikey userId access =
    newApikey access userId |> Task.map (E.string >> Answer)


newApikey : Access -> String -> Task Problem String
newApikey access userId =
    Api.post access (Api.at [ "user_profiles", userId, "reset_apikey" ]) Nothing (D.field "apikey" D.string)


profiles : Access -> Reply
profiles access =
    Api.get access "/user_profiles" (listOf profile) |> Task.map Answer


createUser : { nickname : String, email : String } -> Access -> Reply
createUser { nickname, email } access =
    Api.post access
        "/user_profiles"
        (Just (E.object [ ( "nickname", E.string nickname ), ( "email", E.string email ) ]))
        (D.map E.object profile)
        |> Task.map Answer


deleteUser : String -> Access -> Reply
deleteUser userId access =
    Api.delete access (Api.at [ "user_profiles", userId ]) |> Task.map nothing


pendingRegistrations : Access -> Reply
pendingRegistrations access =
    D.map2 (\fields message -> fields ++ [ ( "message", Maybe.withDefault E.null (Maybe.map E.string message) ) ])
        profile
        (Json.maybe "registration_message" D.string)
        |> listOf
        |> Api.get access "/pending_registrations"
        |> Task.map Answer


approve : String -> Access -> Reply
approve userId access =
    Api.post access (Api.at [ "pending_registrations", userId, "approve" ]) Nothing (Json.text "apikey")
        |> Task.map (E.string >> Answer)


reject : String -> Access -> Reply
reject userId access =
    Api.delete access (Api.at [ "pending_registrations", userId, "reject" ]) |> Task.map nothing


nothing : () -> Done
nothing () =
    Answer E.null


listOf : Decoder (List ( String, E.Value )) -> Decoder E.Value
listOf decoder =
    D.nullable (D.list decoder) |> D.map (Maybe.withDefault [] >> E.list E.object)


profile : Decoder (List ( String, E.Value ))
profile =
    D.succeed
        (\id nickname email state isManager ->
            [ ( "id", E.string id )
            , ( "nickname", E.string nickname )
            , ( "email", E.string email )
            , ( "state", E.string state )
            , ( "isManager", E.bool isManager )
            ]
        )
        |> with (D.field "id" D.string)
        |> with (Json.text "nickname")
        |> with (Json.text "email")
        |> with (Json.text "state")
        |> with (Json.flag "is_manager")
