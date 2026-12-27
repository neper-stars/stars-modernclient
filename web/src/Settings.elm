module Settings exposing (Settings, View(..), init, mineralScales, shown)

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


{-| In kT, the amounts that fill a bar.
-}
mineralScales : List Int
mineralScales =
    [ 100, 500, 1000, 2500, 5000, 7500, 10000, 20000, 30000 ]


{-| The turn without what is hidden, so that hidden things cannot be selected on the map either.
-}
shown : Settings -> Turn -> Turn
shown settings turn =
    { turn
        | scanners = keep settings.scanners turn.scanners
        , minefields = keep settings.minefields turn.minefields
        , fleets =
            if settings.idleOnly then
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
