module Dump exposing (Kind(..), file, kinds, title)

{-| "Dump to Text File" of the original: tables for a spreadsheet, exactly as its DumpUniverse, DumpPlanets and DumpFleets
write them, for the tools of the players that read these files.
-}

import Orders
import Turn exposing (Fleet, Minerals, Planet, PlanetId(..), Production, Turn)


type Kind
    = Universe
    | Planets
    | Fleets


{-| In the order of the menu.
-}
kinds : List Kind
kinds =
    [ Universe, Planets, Fleets ]


title : Kind -> String
title kind =
    case kind of
        Universe ->
            "Universe Definition"

        Planets ->
            "Planet Information"

        Fleets ->
            "Fleet Information"


file : Turn -> Kind -> { name : String, content : String }
file turn kind =
    let
        table extension header rows =
            { name = turn.game ++ extension, content = header :: rows |> List.map (\cells -> String.join "\t" cells ++ "\u{000D}\n") |> String.concat }

        numberOf planet =
            let
                (PlanetId id) =
                    planet.id
            in
            id

        planets =
            List.sortBy numberOf turn.planets
    in
    case kind of
        Universe ->
            table ".map" [ "#", "X", "Y", "Name" ] (List.map (\planet -> [ String.fromInt (numberOf planet + 1), String.fromInt planet.position.x, String.fromInt planet.position.y, planet.name ]) planets)

        Planets ->
            table ".pla" planetHeader (planets |> List.filter (.reported >> (/=) Nothing) |> List.map (planetRow turn))

        Fleets ->
            table ".fle" fleetHeader (turn.fleets |> List.sortBy (\fleet -> ( fleet.owner, fleet.number )) |> List.map (fleetRow turn))


planetHeader : List String
planetHeader =
    [ "Planet Name", "Owner", "Starbase Type", "Report Age", "Population", "Value", "Production Queue", "Mines", "Factories", "Def %", "S Iron", "S Bora", "S Germ", "Iron MR", "Bora MR", "Germ MR", "Iron MC", "Bora MC", "Germ MC", "Resources" ]


planetRow : Turn -> Planet -> List String
planetRow turn planet =
    let
        owner =
            planet.owner |> Maybe.map (Turn.ownerName turn) |> Maybe.withDefault ""

        -- A planet can have been seen without a scan
        scanned =
            planet.concentration /= Nothing

        own f =
            planet.economy |> Maybe.map f |> Maybe.withDefault ""

        installed f =
            Maybe.map2 (\_ installations -> String.fromInt (f installations)) planet.economy planet.installations |> Maybe.withDefault ""
    in
    [ planet.name
    , owner
    , planet.starbaseDesign
    , planet.reported |> Maybe.map (\year -> String.fromInt (turn.year - year)) |> Maybe.withDefault ""
    , if planet.owner /= Nothing && scanned then
        String.fromInt planet.population

      else
        ""
    , planet.value |> Maybe.map (\value -> String.fromInt value ++ "%") |> Maybe.withDefault ""
    , own (.queue >> top)
    , installed .mines
    , installed .factories
    , own (.coverage >> defended)
    ]
        ++ (if scanned then
                minerals (Maybe.withDefault (Minerals 0 0 0) planet.surface |> Just)

            else
                minerals Nothing
           )
        -- The original does not count what fleets mine
        ++ (if planet.owner == Nothing then
                minerals (Maybe.map (\_ -> Minerals -1 -1 -1) planet.mined)

            else
                minerals planet.mined
           )
        ++ minerals planet.concentration
        ++ [ own (.resources >> String.fromInt) ]


minerals : Maybe Minerals -> List String
minerals known =
    case known of
        Just { ironium, boranium, germanium } ->
            List.map String.fromInt [ ironium, boranium, germanium ]

        Nothing ->
            [ "", "", "" ]


{-| 9.05% is written 9.5%, as in the original.
-}
defended : Float -> String
defended coverage =
    let
        hundredths =
            floor (coverage * 10000 + 0.001)
    in
    String.fromInt (hundredths // 100) ++ "." ++ String.fromInt (modBy 100 hundredths) ++ "%"


{-| What the queue does first. The mark says when it is done: "\*" next year, "#" if only the first one is, "!" too late.
The character after it tells the kinds of items apart: the original draws their list with it.
-}
top : List Production -> String
top queue =
    case List.filter (\item -> item.last > 0) queue of
        item :: _ ->
            let
                mark =
                    if (item.first > 1 && item.first < 100) || (item.first == 100 && item.auto) then
                        " "

                    else if item.first == 1 && item.last == 1 then
                        "*"

                    else if item.first < 100 then
                        "#"

                    else
                        "!"

                shift =
                    (if item.auto then
                        2

                     else
                        0
                    )
                        + (if List.member item.name [ "Terraform Environment", "Min Terraform", "Max Terraform" ] then
                            1

                           else
                            0
                          )

                count =
                    String.fromInt item.count
                        |> String.padLeft 5 ' '
                        |> String.toList
                        |> List.indexedMap
                            (\index char ->
                                if index == 0 then
                                    Char.fromCode (Char.toCode char + shift)

                                else if index == 4 && item.auto && item.name == "Alchemy" then
                                    '*'

                                else
                                    char
                            )
                        |> String.fromList
            in
            mark ++ count ++ item.name

        [] ->
            "      --- Queue is Empty ---"


fleetHeader : List String
fleetHeader =
    [ "Fleet Name", "X", "Y", "Planet", "Destination", "Battle Plan", "Ship Cnt", "Iron", "Bora", "Germ", "Col", "Fuel" ]


fleetRow : Turn -> Fleet -> List String
fleetRow turn fleet =
    let
        ( plan, going ) =
            case fleet.orders of
                Just { battlePlan } ->
                    ( turn.battlePlans |> List.filter (\one -> one.id == battlePlan) |> List.head |> Maybe.map (.strategy >> .name) |> Maybe.withDefault ""
                    , case Orders.destination turn fleet of
                        "--" ->
                            "-- "

                        place ->
                            place
                    )

                Nothing ->
                    ( "", "" )
    in
    [ Turn.ownerName turn fleet.owner ++ " " ++ fleet.name
    , String.fromInt fleet.position.x
    , String.fromInt fleet.position.y
    , Turn.planetAt fleet.position turn |> Maybe.map .name |> Maybe.withDefault ""
    , going
    , plan
    , String.fromInt fleet.ships
    ]
        ++ (case fleet.cargo of
                Just cargo ->
                    minerals (Just cargo.minerals) ++ [ String.fromInt (cargo.colonists // 100), String.fromInt cargo.fuel ]

                Nothing ->
                    [ "0", "0", "0", "0", "0" ]
           )
