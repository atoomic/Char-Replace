#!/usr/bin/perl -w

# Tests that the general path keeps its output within the allocated buffer
# when early expansions are followed by long runs of unexpanded bytes.

use strict;
use warnings;

use Test2::Bundle::Extended;
use Test2::Tools::Explain;
use Test2::Plugin::NoWarnings;

use B ();
use Char::Replace;

# Asserts the result string and that SvCUR stays below SvLEN.
sub check_result {
    my ( $got, $expect, $label ) = @_;
    is $got, $expect, "$label: content";
    my $pv = B::svref_2object( \$got );
    ok $pv->CUR < $pv->LEN, "$label: CUR < LEN"
        or diag "CUR=" . $pv->CUR . " LEN=" . $pv->LEN;
}

my @shapes = ( [ 16, 1000 ], [ 17, 1000 ], [ 100, 1000 ], [ 100, 5000 ], [ 1000, 64 ], [ 3, 10_000 ] );

{
    note "PV expansion followed by unmapped bytes";
    my $map = [];
    $map->[ ord '<' ] = '&lt;';
    for my $s (@shapes) {
        my ( $n, $tail ) = @$s;
        my $in     = ( '<' x $n ) . ( 'a' x $tail );
        my $expect = ( '&lt;' x $n ) . ( 'a' x $tail );
        check_result( Char::Replace::replace( $in, $map ), $expect, "replace n=$n tail=$tail" );
        my ($r) = Char::Replace::replace_list( [$in], $map );
        check_result( $r, $expect, "replace_list n=$n tail=$tail" );
    }
}

{
    note "PV expansion followed by IV-mapped bytes";
    my $map = [];
    $map->[ ord '<' ] = '&lt;';
    $map->[ ord 'a' ] = ord 'b';
    my $in = ( '<' x 100 ) . ( 'a' x 1000 );
    check_result( Char::Replace::replace( $in, $map ), ( '&lt;' x 100 ) . ( 'b' x 1000 ), "IV tail" );
}

{
    note "coderef expansion followed by coderef returning undef";
    my $map = [];
    $map->[ ord '<' ] = sub { '&lt;' };
    $map->[ ord 'a' ] = sub { undef };
    my $in = ( '<' x 100 ) . ( 'a' x 1000 );
    check_result( Char::Replace::replace( $in, $map ), ( '&lt;' x 100 ) . ( 'a' x 1000 ), "coderef + undef tail" );
}

{
    note "PV expansion followed by UTF-8 multi-byte characters";
    my $map = [];
    $map->[ ord '<' ] = '&lt;';
    my $in = ( '<' x 100 ) . ( "\x{e9}" x 1000 );
    utf8::upgrade($in);
    my $expect = ( '&lt;' x 100 ) . ( "\x{e9}" x 1000 );
    check_result( Char::Replace::replace( $in, $map ), $expect, "UTF-8 tail" );
}

{
    note "sweep: every output length up to a few buffer doublings";
    my $map = [];
    $map->[ ord 'x' ] = 'XXXXXXXX';
    my $bad = 0;
    for my $n ( 0 .. 40 ) {
        for my $tail ( 0 .. 300 ) {
            my $got = Char::Replace::replace( ( 'x' x $n ) . ( '.' x $tail ), $map );
            my $pv  = B::svref_2object( \$got );
            $bad++ if $pv->CUR >= $pv->LEN || $got ne ( 'XXXXXXXX' x $n ) . ( '.' x $tail );
        }
    }
    is $bad, 0, "no result exceeds its buffer or differs from the expected string";
}

{
    note "sweep: UTF-8 sequences of every length crossing a buffer doubling";
    my $map = [];
    $map->[ ord 'x' ] = 'XXXXXXXX';
    my $bad = 0;
    for my $char ( "\x{e9}", "\x{263a}", "\x{1f600}" ) {
        for my $n ( 0 .. 24 ) {
            for my $tail ( 0 .. 120 ) {
                my $in = ( 'x' x $n ) . ( $char x $tail );
                utf8::upgrade($in);
                my $got = Char::Replace::replace( $in, $map );
                my $pv  = B::svref_2object( \$got );
                $bad++ if $pv->CUR >= $pv->LEN || $got ne ( 'XXXXXXXX' x $n ) . ( $char x $tail );
            }
        }
    }
    is $bad, 0, "no UTF-8 result exceeds its buffer or differs from the expected string";
}

{
    note "sweep: integer entries after expansions, byte and UTF-8 output";
    my @m;
    $m[ ord '<' ] = 'XXXXXXXX';
    $m[ ord 'a' ] = 66;
    $m[ ord 'b' ] = 200;
    my $bad = 0;
    for my $n ( 0 .. 40 ) {
        for my $tail ( 0 .. 200 ) {
            my $got = Char::Replace::replace( ( '<' x $n ) . ( 'a' x $tail ) . 'b', \@m );
            my $pv  = B::svref_2object( \$got );
            $bad++ if $pv->CUR >= $pv->LEN || $got ne ( 'XXXXXXXX' x $n ) . ( 'B' x $tail ) . chr(200);
            my $u = ( '<' x $n ) . ( 'a' x $tail ) . "\x{263a}b";
            utf8::upgrade($u);
            my $g2 = Char::Replace::replace( $u, \@m );
            $bad++ if $g2 ne ( 'XXXXXXXX' x $n ) . ( 'B' x $tail ) . "\x{263a}" . chr(200);
        }
    }
    is $bad, 0, "integer entries: no result exceeds its buffer or differs from the expected string";
}

done_testing;
