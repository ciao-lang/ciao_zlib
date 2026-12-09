:- module(_, [], [assertions]).

:- doc(title, "Writing zip archives").
:- doc(author, "The Ciao Development Team").

:- doc(module, "Writes a zip archive from a list of entries, each file
   compressed with raw deflate (method 8, zlib level 9) or stored
   (method 0) when deflate is not smaller (see @lib{zlib}).  All
   entries get the same date (1980-01-01 00:00) and keep the given
   order, so the same entries give the same bytes.  No zip64: at most
   65534 entries and sizes below 4 GB.  Entry names are relative paths
   in ASCII.").

:- use_module(engine(stream_basic), [open/4, close/1]).
:- use_module(engine(io_basic), [put_byte/2]).
:- use_module(library(lists), [length/2]).
:- use_module(ciao_zlib(zlib), [zlib_deflate_file/7, zlib_write_buf/2, zlib_free_buf/1]).

:- export(zip_write/2).
:- pred zip_write(File, Entries) # "Write to @var{File} a zip archive
   with @var{Entries}, a list of @tt{Name-Src}: @var{Name} the entry
   name (a relative path), @var{Src} @tt{file(Path)} (the contents of
   @var{Path}) or @tt{empty}.".

zip_write(File, Entries) :-
    length(Entries, N),
    ( N < 65535 -> true
    ; throw(error(too_many_entries(N), zip_write/2))
    ),
    open(File, write, S, [type(binary)]),
    catch(zip_write_(Entries, S), E, (close(S), throw(E))),
    close(S).

zip_write_(Entries, S) :-
    write_entries(Entries, S, 0, Offset, Cds),
    write_central(Cds, S, 0, CdSize),
    length(Cds, N),
    % End of central directory
    le32(S, 0x06054b50),
    le16(S, 0), le16(S, 0), % this disk, disk with the central directory
    le16(S, N), le16(S, N),
    le32_checked(S, CdSize),
    le32_checked(S, Offset),
    le16(S, 0). % no comment

write_entries([], _, Offset, Offset, []).
write_entries([Name-Src|Es], S, Offset0, Offset, [cd(NameCs, Method, Crc, CSize, USize, Offset0)|Cds]) :-
    name_codes(Name, NameCs),
    length(NameCs, NameLen),
    entry_data(Src, Method, Crc, CSize, USize, Data),
    % (the C buffer of Data is freed if writing fails)
    catch(write_entry(S, NameCs, NameLen, Method, Crc, CSize, USize, Data), E,
          (free_data(Data), throw(E))),
    Offset1 is Offset0 + 30 + NameLen + CSize,
    write_entries(Es, S, Offset1, Offset, Cds).

% Local file header and data
write_entry(S, NameCs, NameLen, Method, Crc, CSize, USize, Data) :-
    le32(S, 0x04034b50),
    le16(S, 20), % version needed (2.0: deflate)
    le16(S, 0), % flags
    le16(S, Method),
    dos_time(S),
    le32(S, Crc),
    le32_checked(S, CSize),
    le32_checked(S, USize),
    le16(S, NameLen),
    le16(S, 0), % no extra field
    put_bytes(NameCs, S),
    put_data(Data, S).

write_central([], _, Size, Size).
write_central([cd(NameCs, Method, Crc, CSize, USize, Offset)|Cds], S, Size0, Size) :-
    length(NameCs, NameLen),
    le32(S, 0x02014b50),
    le16(S, 20), % version made by (2.0, MS-DOS attributes)
    le16(S, 20), % version needed
    le16(S, 0), % flags
    le16(S, Method),
    dos_time(S),
    le32(S, Crc),
    le32(S, CSize),
    le32(S, USize),
    le16(S, NameLen),
    le16(S, 0), le16(S, 0), % no extra field, no comment
    le16(S, 0), % disk number
    le16(S, 0), % internal attributes
    le32(S, 0), % external attributes
    le32_checked(S, Offset),
    put_bytes(NameCs, S),
    Size1 is Size0 + 46 + NameLen,
    write_central(Cds, S, Size1, Size).

% 1980-01-01 00:00 (time 0, date: day 1, month 1, year 1980+0)
dos_time(S) :- le16(S, 0), le16(S, 0x0021).

name_codes(Name, Cs) :-
    atom_codes(Name, Cs),
    ( Cs = [0'/|_] -> throw(error(absolute_entry_name(Name), zip_write/2))
    ; ascii(Cs) -> true
    ; throw(error(non_ascii_entry_name(Name), zip_write/2))
    ).

ascii([]).
ascii([C|Cs]) :- C > 0, C < 128, ascii(Cs).

% Method, CRC-32, compressed and uncompressed size, and data of an
% entry: none, or buf(B) (a buffer of zlib_deflate_file/7)
entry_data(empty, 0, 0, 0, 0, none) :- !.
entry_data(file(Path), Method, Crc, CSize, USize, buf(B)) :- !,
    zlib_deflate_file(Path, 9, Method, Crc, USize, CSize, B).
entry_data(Src, _, _, _, _, _) :-
    throw(error(domain_error(zip_entry_source, Src), zip_write/2)).

put_data(none, _).
put_data(buf(B), S) :- zlib_write_buf(B, S).

free_data(none).
free_data(buf(B)) :- zlib_free_buf(B).

put_bytes([], _).
put_bytes([B|Bs], S) :- put_byte(S, B), put_bytes(Bs, S).

le16(S, X) :-
    B0 is X /\ 0xff, B1 is (X >> 8) /\ 0xff,
    put_byte(S, B0), put_byte(S, B1).

le32(S, X) :-
    B0 is X /\ 0xff, B1 is (X >> 8) /\ 0xff,
    B2 is (X >> 16) /\ 0xff, B3 is (X >> 24) /\ 0xff,
    put_byte(S, B0), put_byte(S, B1), put_byte(S, B2), put_byte(S, B3).

le32_checked(S, X) :-
    ( X < 0xffffffff -> le32(S, X)
    ; throw(error(too_large_for_zip32(X), zip_write/2))
    ).
