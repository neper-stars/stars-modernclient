module Draft exposing (Draft, alreadySubmitted, canUndo, decoder, empty, encode, give, letters, orders, reopen, replaces, submit, submitted, undo)

{-| The orders of this year. They are the only thing that the player changes: what they see is always the turn of the
server, with these orders.
-}

import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode
import Order exposing (Letter, Order(..))
import Turn


{-| `past` has the earlier lists, the latest first.
-}
type Draft
    = Draft { orders : List Order, past : List (List Order), submitted : Bool, replaces : Bool }


empty : Draft
empty =
    Draft { orders = [], past = [], submitted = False, replaces = False }


{-| In the order in which they are done.
-}
orders : Draft -> List Order
orders (Draft draft) =
    draft.orders


{-| The messages to the other players, from the first one that was written.
-}
letters : Draft -> List Letter
letters =
    let
        letterOf order =
            case order of
                SendMessage letter ->
                    Just letter

                _ ->
                    Nothing
    in
    orders >> List.filterMap letterOf >> List.sortBy .id


{-| Several orders given together are undone together. Nothing changes after the submission.
-}
give : List Order -> Draft -> Draft
give new (Draft draft) =
    if List.isEmpty new || draft.submitted then
        Draft draft

    else
        Draft { draft | orders = List.foldl add draft.orders new, past = draft.orders :: draft.past }


{-| It takes the place of an older one for the same subject, but not of one from before a change of the fleets.
-}
add : Order -> List Order -> List Order
add order list =
    let
        ( before, after ) =
            splitAtLast Order.changesFleets list

        replaced =
            List.filter (Order.replaces order >> not)

        -- A number can be the one of another plan after a deletion
        ( others, present ) =
            splitAtLast Order.deletesBattlePlan list
    in
    if Order.takesBack order then
        replaced list

    else if List.any (Order.replacesInPlace order) present then
        others
            ++ List.map
                (\old ->
                    if Order.replacesInPlace order old then
                        order

                    else
                        old
                )
                present

    else if Order.isOfFleet order then
        before ++ replaced after ++ [ order ]

    else
        replaced list ++ [ order ]


{-| The last one is in the first part.
-}
splitAtLast : (a -> Bool) -> List a -> ( List a, List a )
splitAtLast is list =
    List.foldr
        (\item ( before, after ) ->
            if List.isEmpty before && not (is item) then
                ( [], item :: after )

            else
                ( item :: before, after )
        )
        ( [], [] )
        list


canUndo : Draft -> Bool
canUndo (Draft draft) =
    not draft.submitted && not (List.isEmpty draft.past)


undo : Draft -> Draft
undo (Draft draft) =
    case ( draft.submitted, draft.past ) of
        ( False, before :: past ) ->
            Draft { draft | orders = before, past = past }

        _ ->
            Draft draft


submitted : Draft -> Bool
submitted (Draft draft) =
    draft.submitted


submit : Draft -> Draft
submit (Draft draft) =
    Draft { draft | submitted = True, past = [] }


{-| To change orders after their submission. The server keeps the submitted ones until these replace them.
-}
reopen : Draft -> Draft
reopen (Draft draft) =
    restore draft.orders False True


{-| The server has orders that this browser does not know, for example those of another device.
-}
alreadySubmitted : Draft -> Draft
alreadySubmitted (Draft draft) =
    Draft { draft | replaces = True }


{-| Whether the next submission replaces another one.
-}
replaces : Draft -> Bool
replaces (Draft draft) =
    draft.replaces


encode : Draft -> Encode.Value
encode (Draft draft) =
    Encode.object
        [ ( "schema", Encode.int Turn.schema )
        , ( "orders", Encode.list Order.encode draft.orders )
        , ( "submitted", Encode.bool draft.submitted )
        , ( "replaces", Encode.bool draft.replaces )
        ]


{-| The earlier lists are not saved: after that, orders are undone one by one.
-}
decoder : Decoder Draft
decoder =
    Decode.field "schema" Decode.int
        |> Decode.andThen
            (\version ->
                if version >= oldest && version <= Turn.schema then
                    Decode.map3 restore
                        (Decode.field "orders" (Decode.list Order.decoder))
                        (Decode.field "submitted" Decode.bool)
                        -- not in the drafts of older versions
                        (Decode.maybe (Decode.field "replaces" Decode.bool) |> Decode.map (Maybe.withDefault False))

                else
                    Decode.fail "other version"
            )


{-| The first schema whose orders mean the same today: a new version of the client keeps the orders of the year. It must
change with an order that is written in another way, and not with what the turn says nor with new orders.
-}
oldest : Int
oldest =
    29


restore : List Order -> Bool -> Bool -> Draft
restore list sent replacing =
    Draft
        { orders = list
        , past =
            if sent then
                []

            else
                List.range 0 (List.length list - 1) |> List.map (\count -> List.take count list) |> List.reverse
        , submitted = sent
        , replaces = replacing
        }
