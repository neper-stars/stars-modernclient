module Order exposing (Order(..), PlanetSettings, Research, decoder, describe, encode, replaces, submission)

{-| What the player decides, as described in engine/game/orders.go. Orders say what the player wants, and not what
changes: the last one for the same subject is enough.
-}

import Format
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Turn exposing (PacketTarget, PlanetId(..), QueueItem, Turn)


type Order
    = ChangeResearch Research
    | ChangeSettings PlanetSettings
    | ChangeQueue PlanetId (List QueueItem)


{-| `next` can also be "same" or "lowest".
-}
type alias Research =
    { percent : Int
    , current : String
    , next : String
    }


type alias PlanetSettings =
    { planet : PlanetId
    , researchGetsLeftovers : Bool
    , route : Maybe PlanetId
    , packets : Maybe PacketTarget
    }


{-| Whether the first one makes the second one useless.
-}
replaces : Order -> Order -> Bool
replaces new old =
    case ( new, old ) of
        ( ChangeResearch _, ChangeResearch _ ) ->
            True

        ( ChangeSettings a, ChangeSettings b ) ->
            a.planet == b.planet

        ( ChangeQueue a _, ChangeQueue b _ ) ->
            a == b

        _ ->
            False


{-| For the player: what it is about, then the details.
-}
describe : Turn -> Order -> ( String, List String )
describe turn order =
    let
        name id =
            Turn.planetWith id turn |> Maybe.map .name |> Maybe.withDefault "Unknown"
    in
    case order of
        ChangeResearch { percent, current, next } ->
            ( "Research"
            , [ "Currently Researching: " ++ Format.field current
              , "Next field to research: " ++ Format.field next
              , "Resources budgeted for research: " ++ String.fromInt percent ++ "%"
              ]
            )

        ChangeSettings settings ->
            ( name settings.planet
            , [ "Contribute only leftover resources to research: "
                    ++ (if settings.researchGetsLeftovers then
                            "Yes"

                        else
                            "No"
                       )
              ]
            )

        ChangeQueue id items ->
            ( "Production Queue for " ++ name id
            , if List.isEmpty items then
                [ "--- Queue is Empty ---" ]

              else
                List.map (\item -> Format.production { name = Turn.productName id item turn, auto = item.auto, count = item.count }) items
            )



-- JSON


submission : List Order -> Encode.Value
submission orders =
    Encode.object [ ( "schema", Encode.int Turn.schema ), ( "orders", Encode.list encode orders ) ]


encode : Order -> Encode.Value
encode order =
    let
        nullable encoder =
            Maybe.map encoder >> Maybe.withDefault Encode.null
    in
    case order of
        ChangeResearch { percent, current, next } ->
            Encode.object
                [ ( "research"
                  , Encode.object [ ( "percent", Encode.int percent ), ( "current", Encode.string current ), ( "next", Encode.string next ) ]
                  )
                ]

        ChangeSettings { planet, researchGetsLeftovers, route, packets } ->
            Encode.object
                [ ( "settings"
                  , Encode.object
                        [ ( "planet", planetId planet )
                        , ( "researchGetsLeftovers", Encode.bool researchGetsLeftovers )
                        , ( "route", nullable planetId route )
                        , ( "packets", nullable (\to -> Encode.object [ ( "planet", planetId to.planet ), ( "warp", Encode.int to.warp ) ]) packets )
                        ]
                  )
                ]

        ChangeQueue planet items ->
            Encode.object
                [ ( "production", Encode.object [ ( "planet", planetId planet ), ( "items", Encode.list Turn.encodeQueueItem items ) ] ) ]


planetId : PlanetId -> Encode.Value
planetId (PlanetId id) =
    Encode.int id


decoder : Decoder Order
decoder =
    let
        planet =
            Decode.field "planet" (Decode.map PlanetId Decode.int)
    in
    Decode.oneOf
        [ Decode.field "research"
            (Decode.map3 Research
                (Decode.field "percent" Decode.int)
                (Decode.field "current" Decode.string)
                (Decode.field "next" Decode.string)
            )
            |> Decode.map ChangeResearch
        , Decode.field "settings"
            (Decode.map4 PlanetSettings
                planet
                (Decode.field "researchGetsLeftovers" Decode.bool)
                (Decode.field "route" (Decode.nullable (Decode.map PlanetId Decode.int)))
                (Decode.field "packets" (Decode.nullable (Decode.map2 PacketTarget planet (Decode.field "warp" Decode.int))))
            )
            |> Decode.map ChangeSettings
        , Decode.field "production" (Decode.map2 ChangeQueue planet (Decode.field "items" (Decode.list Turn.queueItem)))
        ]
