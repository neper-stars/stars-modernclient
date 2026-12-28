module Lobby.Json exposing (flag, list, maybe, number, sent, text, with)

{-| neper does not send the fields that are false, empty or zero.
-}

import Json.Decode as D exposing (Decoder)
import Json.Encode as E


{-| A field, or this value when it is missing or null.
-}
optional : String -> Decoder a -> a -> Decoder a
optional name decoder missing =
    D.maybe (D.field name (D.nullable D.value))
        |> D.andThen
            (\found ->
                case found of
                    Just (Just _) ->
                        D.field name decoder

                    _ ->
                        D.succeed missing
            )


text : String -> Decoder String
text name =
    optional name D.string ""


number : String -> Decoder Int
number name =
    optional name D.int 0


flag : String -> Decoder Bool
flag name =
    optional name D.bool False


list : String -> Decoder a -> Decoder (List a)
list name decoder =
    optional name (D.list decoder) []


maybe : String -> Decoder a -> Decoder (Maybe a)
maybe name decoder =
    optional name (D.map Just decoder) Nothing


{-| The next argument of a function.
-}
with : Decoder a -> Decoder (a -> b) -> Decoder b
with =
    D.map2 (|>)


{-| An object without the fields that have no value.
-}
sent : List ( String, Maybe E.Value ) -> E.Value
sent fields =
    fields
        |> List.filterMap (\( name, value ) -> Maybe.map (Tuple.pair name) value)
        |> E.object
