:- module(_, [], [ciaobld(bundlehooks)]).

:- doc(title,  "Bundle Hooks for zlib Bindings").

% ---------------------------------------------------------------------------
% Configuration

:- use_module(ciaobld(detcheader), [detect_c_headers/1]).

% The system's zlib (src/zlib.pl links it with -lz): its header is in
% the C compiler's include path (its development files: zlib1g-dev in
% Debian, zlib-devel in Fedora, zlib-dev in Alpine; in the SDK in macOS)
% (hook)
can_enable(R) :-
    ( detect_c_headers(['zlib.h']) -> R = yes
    ; R = no("zlib has not been detected (zlib.h); install its development files first to use the zlib interface")
    ).
