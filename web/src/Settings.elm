module Settings exposing (Settings, Switch(..), View(..), flip, init, isOn, mineralScales, shown)

{-| What the player wants to see on the map.
-}

import Turn exposing (Turn)


type alias Settings =
    { view : View
    , names : Bool
    , ships : Bool
    , routes : Bool
    , scanners : Bool
    , minefields : Bool
    , idleOnly : Bool
    , mineralScale : Int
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


init : Settings
init =
    { view = Normal
    , names = True
    , ships = False
    , routes = True
    , scanners = True
    , minefields = True
    , idleOnly = False
    , mineralScale = 5000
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
            { settings | minefields = not settings.minefields }

        IdleOnly ->
            { settings | idleOnly = not settings.idleOnly }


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
    in
    { turn
        | scanners = keep settings.scanners turn.scanners
        , minefields = keep settings.minefields turn.minefields
        , packets = keep players turn.packets
        , salvages = keep players turn.salvages
        , wormholes = keep players turn.wormholes
        , traders = keep players turn.traders
        , fleets =
            if not players then
                []

            else if settings.idleOnly then
                List.filter (\fleet -> fleet.owner /= turn.player || List.isEmpty fleet.route) turn.fleets

            else
                turn.fleets
    }


keep : Bool -> List a -> List a
keep visible list =
    if visible then
        list

    else
        []
