module Strategies exposing (describe, foes, nameOf, preys, tactics)

{-| The words of the original for battle plans, in its order.
-}

import Turn exposing (Foes(..), Prey(..), Strategy, Tactic(..), Turn)


preys : List ( String, Prey )
preys =
    [ ( "None/Disengage", NoPrey )
    , ( "Any", AnyPrey )
    , ( "Starbase", Starbases )
    , ( "Armed Ships", ArmedShips )
    , ( "Bombers/Freighters", BombersFreighters )
    , ( "Unarmed Ships", UnarmedShips )
    , ( "Fuel Transports", FuelTransports )
    , ( "Freighters", Freighters )
    ]


tactics : List ( String, Tactic )
tactics =
    [ ( "Disengage", Disengage )
    , ( "Disengage if challenged", DisengageIfChallenged )
    , ( "Minimize damage to self", MinimizeDamageToSelf )
    , ( "Maximize net damage", MaximizeNetDamage )
    , ( "Maximize damage ratio", MaximizeDamageRatio )
    , ( "Maximize damage", MaximizeDamage )
    ]


foes : Turn -> List ( String, Foes )
foes turn =
    [ ( "Nobody", Nobody ), ( "Enemies", Enemies ), ( "Neutrals & Enemies", NeutralsAndEnemies ), ( "Everyone", Everyone ) ]
        ++ List.map (\id -> ( Turn.playerName turn id, OnePlayer id )) turn.battlePlanRules.foes


nameOf : List ( String, a ) -> a -> String
nameOf words value =
    words |> List.filter (Tuple.second >> (==) value) |> List.head |> Maybe.map Tuple.first |> Maybe.withDefault "Unknown"


describe : Turn -> Strategy -> List String
describe turn { primary, secondary, tactic, attack, dumpCargo } =
    let
        line name words value =
            [ name ++ ": " ++ nameOf words value ]
    in
    List.concat
        [ line "Primary Target" preys primary
        , line "Secondary Target" preys secondary
        , line "Tactic" tactics tactic
        , if List.isEmpty turn.battlePlanRules.foes then
            []

          else
            line "Attack Who" (foes turn) attack
        , if dumpCargo then
            [ "Dump Cargo" ]

          else
            []
        ]
