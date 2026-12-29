module Lobby.Date exposing (local)

{-| Dates as astrum shows them.
-}

import Time


local : Time.Zone -> Time.Posix -> String
local zone date =
    let
        two number =
            String.padLeft 2 '0' (String.fromInt number)
    in
    String.fromInt (Time.toYear zone date)
        ++ "-"
        ++ two (monthNumber (Time.toMonth zone date))
        ++ "-"
        ++ two (Time.toDay zone date)
        ++ " "
        ++ two (Time.toHour zone date)
        ++ ":"
        ++ two (Time.toMinute zone date)


monthNumber : Time.Month -> Int
monthNumber month =
    case month of
        Time.Jan ->
            1

        Time.Feb ->
            2

        Time.Mar ->
            3

        Time.Apr ->
            4

        Time.May ->
            5

        Time.Jun ->
            6

        Time.Jul ->
            7

        Time.Aug ->
            8

        Time.Sep ->
            9

        Time.Oct ->
            10

        Time.Nov ->
            11

        Time.Dec ->
            12
