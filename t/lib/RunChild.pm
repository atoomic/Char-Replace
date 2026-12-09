package RunChild;

# Runs Perl code in a child process, so a crash fails one test, not the suite.

use strict;
use warnings;

use Exporter 'import';
our @EXPORT = ('run_child');

# Returns ( $exit_status, $stdout ) of `perl -e $code` with the parent's @INC.
sub run_child {
    my ($code) = @_;
    open( my $fh, '-|', $^X, ( map { "-I$_" } grep { !ref } @INC ), '-e', $code )
        or die "cannot run $^X: $!";
    my $out = do { local $/; <$fh> };
    close $fh;
    return ( $?, defined $out ? $out : '' );
}

1;
