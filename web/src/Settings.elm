module Settings exposing
    ( Settings
    , Switch(..)
    , View(..)
    , chooseClasses
    , chooseDesigns
    , chooseMinefields
    , flip
    , init
    , isOn
    , mineralScales
    , setScannerPercent
    , shipsShown
    , shown
    )

{-| What the player wants to see on the map, their zip orders, and how they arrange the screen.
-}

import Choice exposing (Choice)
import Layout
import Report
import Tiles
import Turn exposing (Fleet, Relation(..), ShipClass, Turn)
import ZipOrders exposing (ZipOrders)


{-| The choices of designs and classes only count when their filter is on. The numbers of designs only have a meaning
in a game: Settings.Storage keeps them apart. `battleSpeed` goes from 1 to 5.
-}
type alias Settings =
    { view : View
    , names : Bool
    , ships : Bool
    , routes : Bool
    , scanners : Bool
    , minefields : Bool
    , minefieldsOf : Choice Relation
    , playerColors : Bool
    , scannerPercent : Int
    , idleOnly : Bool
    , designFilter : Bool
    , designs : Choice Int
    , classFilter : Bool
    , classes : Choice ShipClass
    , mineralScale : Int
    , battleSpeed : Int
    , zipOrders : ZipOrders
    , tiles : Tiles.Arrangements
    , layout : Layout.Arrangement
    , reports : Report.State
    }


{-| How the planets are drawn.
-}
type View
    = Normal
    | Surface
    | Concentration
    | Value
    | Population
    | NoPlayers


type Switch
    = Names
    | Ships
    | Routes
    | Scanners
    | Minefields
    | IdleOnly
    | DesignFilter
    | ClassFilter


init : Settings
init =
    { view = Normal
    , names = True
    , ships = False
    , routes = True
    , scanners = True
    , minefields = True
    , minefieldsOf = Choice.all
    , playerColors = False
    , scannerPercent = 100
    , idleOnly = False
    , designFilter = False
    , designs = Choice.none
    , classFilter = False
    , classes = Choice.none
    , mineralScale = 5000
    , battleSpeed = 2
    , zipOrders = ZipOrders.init
    , tiles = Tiles.init
    , layout = Layout.init
    , reports = Report.init
    }


isOn : Switch -> Settings -> Bool
isOn switch settings =
    case switch of
        Names ->
            settings.names

        Ships ->
            settings.ships

        Routes ->
            settings.routes

        Scanners ->
            settings.scanners

        Minefields ->
            settings.minefields

        IdleOnly ->
            settings.idleOnly

        DesignFilter ->
            settings.designFilter

        ClassFilter ->
            settings.classFilter


flip : Switch -> Settings -> Settings
flip switch settings =
    case switch of
        Names ->
            { settings | names = not settings.names }

        Ships ->
            { settings | ships = not settings.ships }

        Routes ->
            { settings | routes = not settings.routes }

        Scanners ->
            { settings | scanners = not settings.scanners }

        Minefields ->
            if settings.minefields || anyMinefield settings.minefieldsOf then
                { settings | minefields = not settings.minefields }

            else
                -- After choosing none of them
                { settings | minefields = True, minefieldsOf = Choice.all }

        IdleOnly ->
            { settings | idleOnly = not settings.idleOnly }

        DesignFilter ->
            { settings | designFilter = not settings.designFilter }

        ClassFilter ->
            { settings | classFilter = not settings.classFilter }


anyMinefield : Choice Relation -> Bool
anyMinefield choice =
    List.any (\relation -> Choice.has relation choice) [ Self, Friend, Neutral, Enemy ]


{-| As in the original, choosing turns the minefields on, or off when none is left.
-}
chooseMinefields : (Choice Relation -> Choice Relation) -> Settings -> Settings
chooseMinefields change settings =
    let
        choice =
            change
                (if settings.minefields then
                    settings.minefieldsOf

                 else
                    Choice.none
                )
    in
    { settings | minefields = anyMinefield choice, minefieldsOf = choice }


{-| As in the original, showing something turns the filter on, and hiding never turns it off.
-}
chooseDesigns : List Int -> (Choice Int -> Choice Int) -> Settings -> Settings
chooseDesigns ids change settings =
    let
        choice =
            change settings.designs
    in
    { settings | designs = choice, designFilter = settings.designFilter || addsTo settings.designs choice ids }


chooseClasses : List ShipClass -> (Choice ShipClass -> Choice ShipClass) -> Settings -> Settings
chooseClasses classes change settings =
    let
        choice =
            change settings.classes
    in
    { settings | classes = choice, classFilter = settings.classFilter || addsTo settings.classes choice classes }


addsTo : Choice a -> Choice a -> List a -> Bool
addsTo before after items =
    after == Choice.all || List.any (\item -> Choice.has item after && not (Choice.has item before)) items


{-| Between 2 and 100, as in the original. Changing it turns the scanners on.
-}
setScannerPercent : Int -> Settings -> Settings
setScannerPercent percent settings =
    let
        value =
            clamp 2 100 percent
    in
    { settings | scannerPercent = value, scanners = settings.scanners || value /= settings.scannerPercent }


{-| In kT, the amounts that fill a bar.
-}
mineralScales : List Int
mineralScales =
    [ 100, 500, 1000, 2500, 5000, 7500, 10000, 20000, 30000 ]


{-| The turn without what is hidden, so that hidden things cannot be selected on the map either.
-}
shown : Settings -> Turn -> Turn
shown settings turn =
    let
        players =
            settings.view /= NoPlayers

        part range =
            if settings.scannerPercent == 100 then
                range

            else
                round (toFloat (range * settings.scannerPercent) / 100)
    in
    { turn
        | scanners =
            turn.scanners
                |> keep settings.scanners
                |> List.map (\scanner -> { scanner | range = part scanner.range, penetrating = part scanner.penetrating })
        , minefields =
            turn.minefields
                |> keep settings.minefields
                |> List.filter (\{ owner } -> Choice.has (Turn.relation turn owner) settings.minefieldsOf)
        , packets = keep players turn.packets
        , salvages = keep players turn.salvages
        , wormholes = keep players turn.wormholes
        , traders = keep players turn.traders
        , fleets =
            if players then
                List.filter (\fleet -> shipsShown settings turn fleet > 0) turn.fleets

            else
                []
    }


{-| How many ships of a fleet pass the filters: CShipsScanVis in scan.c of the original. Ships whose class is not
known always do.
-}
shipsShown : Settings -> Turn -> Fleet -> Int
shipsShown settings turn fleet =
    let
        mine =
            fleet.owner == turn.player

        idle =
            if mine then
                List.isEmpty fleet.route && not fleet.busy

            else
                -- The fleets of others that do not move are the ones it hides
                Maybe.withDefault 0 (Maybe.map .warp fleet.seen) > 0

        count wanted =
            fleet.composition |> List.filter wanted |> List.map .ships |> List.sum
    in
    if settings.idleOnly && not idle then
        0

    else if mine && settings.designFilter then
        count (\{ design } -> Choice.has design settings.designs)

    else if not mine && settings.classFilter then
        count (\{ class } -> class |> Maybe.map (\known -> Choice.has known settings.classes) |> Maybe.withDefault True)

    else
        fleet.ships


keep : Bool -> List a -> List a
keep visible list =
    if visible then
        list

    else
        []
