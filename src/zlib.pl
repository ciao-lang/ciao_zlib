:- module(_, [], [assertions, foreign_interface]).

:- doc(title, "zlib bindings").
:- doc(author, "The Ciao Development Team").

:- doc(module, "Raw deflate (RFC 1951) of files with zlib, written
   into Prolog streams by C code, so the bytes never become Prolog
   terms.  A file is compressed into a C buffer first, so that its
   CRC-32 and sizes are known before its data is written (as zip
   local headers need); peak memory is the file and its deflate.").

:- use_module(engine(stream_basic), [stream/1]).

:- use_foreign_source(ciao_zlib(zlib_c)).
:- use_foreign_library([z]). % (the system zlib)

:- export(zlib_deflate_file/7).
:- trust pred zlib_deflate_file(+Path, +Level, -Method, -Crc, -USize, -CSize, -Buf)
   :: atm * int * int * int * int * int * int
   + foreign_low(prolog_zlib_deflate_file)
   # "Read the file @var{Path} and compress it with raw deflate at
   @var{Level} (0 to 9; window 2^15, memory level 8, default
   strategy, as @tt{gzip}).  @var{Buf} is a C buffer with the data:
   the deflate (@var{Method} 8) or, when it is not smaller than the
   file, the file itself (@var{Method} 0).  @var{Crc} is the CRC-32
   of the file, @var{USize} its size and @var{CSize} the size of the
   data.  @var{Buf} must be given to @pred{zlib_write_buf/2} or
   @pred{zlib_free_buf/1} exactly once.".

:- export(zlib_write_buf/2).
:- trust pred zlib_write_buf(+Buf, +Stream) :: int * stream
   + foreign_low(prolog_zlib_write_buf)
   # "Write the data of @var{Buf} to @var{Stream} and free @var{Buf}.".

:- export(zlib_free_buf/1).
:- trust pred zlib_free_buf(+Buf) :: int
   + foreign_low(prolog_zlib_free_buf)
   # "Free @var{Buf} without writing it.".
