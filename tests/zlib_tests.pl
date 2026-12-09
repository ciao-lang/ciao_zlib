:- module(_, [], [assertions, nativeprops]).

:- doc(title, "Tests of ciao_zlib").

:- use_module(ciao_zlib(zlib)).
:- use_module(ciao_zlib(zip_write)).
:- use_module(engine(stream_basic), [open/4, close/1]).
:- use_module(library(lists), [length/2, append/3]).
:- use_module(library(system), [mktemp_in_tmp/2, delete_file/1]).
:- use_module(library(stream_utils), [string_to_file/2, file_to_bytes/2]).

% ---------------------------------------------------------------------------
% zlib

:- export(deflate_string/6).
% Method, CRC-32, sizes and data (as written by zlib_write_buf/2) of a
% file with contents Cs
deflate_string(Cs, Method, Crc, USize, CSize, Data) :-
    mktemp_in_tmp('zlibtestXXXXXX', F),
    string_to_file(Cs, F),
    zlib_deflate_file(F, 9, Method, Crc, USize, CSize, B),
    mktemp_in_tmp('zlibtestXXXXXX', G),
    open(G, write, S, [type(binary)]),
    zlib_write_buf(B, S),
    close(S),
    file_to_bytes(G, Data),
    delete_file(F),
    delete_file(G).

:- test deflate_string(Cs, M, Crc, U, C, _)
   : (Cs = "hello hello hello hello hello hello hello hello\n")
   => (M = 8, Crc = 2668208803, U = 48, C = 12)
   # "Contents that deflate makes smaller are deflated (values of
   Python's zlib)".

:- test deflate_string(Cs, M, Crc, U, C, Data) : (Cs = "ab")
   => (M = 0, Crc = 2659403885, U = 2, C = 2, Data = "ab")
   # "Contents that deflate does not make smaller are stored as they
   are (their deflate has 4 bytes)".

:- test deflate_string(Cs, M, Crc, U, C, Data) : (Cs = "")
   => (M = 0, Crc = 0, U = 0, C = 0, Data = "")
   # "An empty file is stored".

:- export(deflate_missing/1).
deflate_missing(P) :-
    zlib_deflate_file(P, 9, _, _, _, _, B),
    zlib_free_buf(B).

:- test deflate_missing(P) : (P = '/nonexistent/zlibtest')
   + exception(error(existence_error(source_sink, '/nonexistent/zlibtest'), 'zlib:zlib_deflate_file'/7-1))
   # "A missing file is an existence error".

% ---------------------------------------------------------------------------
% zip_write

:- export(zip_bytes/1).
% The bytes of a zip with an empty entry e and an entry a with contents
% "ab" (stored: deflate does not make it smaller)
zip_bytes(Bytes) :-
    mktemp_in_tmp('zipwtestXXXXXX', F),
    string_to_file("ab", F),
    mktemp_in_tmp('zipwtestXXXXXX', Z),
    zip_write(Z, ['e'-empty, 'a'-file(F)]),
    file_to_bytes(Z, Bytes),
    delete_file(F),
    delete_file(Z).

:- export(zip_layout/1).
% Bs has the bytes of the zip of zip_bytes/1: local headers (signature,
% version 20, no flags, method, date 1980-01-01, CRC-32, sizes, name
% length 1) with their names and data, in the given order, then the
% central directory (94 bytes at offset 64) and its end (2 entries)
zip_layout(Bs) :-
    length(Bs, 180),
    Bs = [0'P,0'K,3,4, 20,0, 0,0, 0,0, 0,0,0x21,0, 0,0,0,0, 0,0,0,0, 0,0,0,0, 1,0,0,0, 0'e,
          0'P,0'K,3,4, 20,0, 0,0, 0,0, 0,0,0x21,0, 0x6d,0x48,0x83,0x9e, 2,0,0,0, 2,0,0,0, 1,0,0,0, 0'a, 0'a,0'b
         |_],
    append(_, [0'P,0'K,5,6, 0,0, 0,0, 2,0, 2,0, 94,0,0,0, 64,0,0,0, 0,0], Bs).

:- test zip_bytes(Bs) => zip_layout(Bs)
   # "Two entries, an empty one and a stored one (CRC-32 0x9e83486d)".

:- export(zip_to/2).
zip_to(Z, Es) :- zip_write(Z, Es).

:- test zip_to(Z, Es) : (Z = '/nonexistent/zipwtest.zip', Es = [])
   + exception(error(existence_error(source_sink, '/nonexistent/zipwtest.zip'), _))
   # "An archive that cannot be created is an error".

:- export(zip_tmp/1).
% zip_write/2 of Es to a temporary file (removed)
zip_tmp(Es) :-
    mktemp_in_tmp('zipwtestXXXXXX', Z),
    catch(zip_write(Z, Es), E, (delete_file(Z), throw(E))),
    delete_file(Z).

:- test zip_tmp(Es) : (Es = ['/abs'-empty])
   + exception(error(absolute_entry_name('/abs'), zip_write/2))
   # "Entry names are relative".
