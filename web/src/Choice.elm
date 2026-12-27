module Choice exposing (Choice, all, flip, has, invert, none)

{-| Some of a list of things that can grow: when everything is chosen, what comes later is too.
-}


type Choice a
    = Only (List a)
    | AllBut (List a)


all : Choice a
all =
    AllBut []


none : Choice a
none =
    Only []


has : a -> Choice a -> Bool
has item choice =
    case choice of
        Only items ->
            List.member item items

        AllBut items ->
            not (List.member item items)


flip : a -> Choice a -> Choice a
flip item choice =
    let
        change items =
            if List.member item items then
                List.filter ((/=) item) items

            else
                item :: items
    in
    case choice of
        Only items ->
            Only (change items)

        AllBut items ->
            AllBut (change items)


invert : Choice a -> Choice a
invert choice =
    case choice of
        Only items ->
            AllBut items

        AllBut items ->
            Only items
