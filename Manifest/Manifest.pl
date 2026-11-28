:- bundle(ciao_zlib).
version('0.1').
depends([
    core
]).
alias_paths([
    ciao_zlib = 'src'
]).
lib('src').
test_dir('tests').
