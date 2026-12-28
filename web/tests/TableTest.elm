module TableTest exposing (suite)

import Expect
import Table
import Test exposing (Test, describe, test)


type alias Row =
    { name : String, size : Int, left : Int, right : Int }


rows : List Row
rows =
    [ Row "b" 1 5 0, Row "a" 2 0 5, Row "d" 1 3 3, Row "c" 2 1 1 ]


columns : List (Table.Column Row Never)
columns =
    let
        pair =
            Table.amount "Pair" "" (\{ left, right } -> left + right) String.fromInt
    in
    [ Table.words "Name" "" .name
    , Table.amount "Size" "" .size String.fromInt
    , { pair | parts = [ ( "Left", .left >> Table.Amount ), ( "Right", .right >> Table.Amount ) ] }
    ]


names : Table.State -> String
names state =
    Table.sortRows columns state rows |> List.map .name |> String.concat


by : String -> String -> Bool -> Table.Sort
by column part descending =
    { column = column, part = part, descending = descending }


suite : Test
suite =
    describe "Table"
        [ test "equal rows keep the order of the sort before" <|
            \_ ->
                [ Table.sortedBy "Name"
                , Table.sortedBy "Name" |> Table.thenBy (by "Size" "" False)
                , Table.sortedBy "Name" |> Table.thenBy (by "Name" "" True) |> Table.thenBy (by "Size" "" False)

                -- The other way around, the second level stays
                , Table.sortedBy "Name" |> Table.thenBy (by "Size" "" False) |> Table.thenBy (by "Size" "" True)
                ]
                    |> List.map names
                    |> Expect.equal [ "abcd", "bdac", "dbca", "acbd" ]
        , test "by a part of a column, or by all of it" <|
            \_ ->
                [ by "Pair" "Left" False, by "Pair" "Right" True, by "Pair" "" False ]
                    |> List.map (\sort -> Table.sortedBy "Name" |> Table.thenBy sort |> names)
                    |> Expect.equal [ "acdb", "adcb", "cabd" ]
        ]
