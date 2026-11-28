#!/usr/bin/env perl
use Object::Pad ':experimental(:all)';

package perldoc_pl;

class perldoc_pl : isa(Plack::Runner) : does(Adjust::Params);

use utf8;
use v5.44;

use Plack::Runner;
use Frame::App::Perldoc;
use IO::Handle::Common;

field $argv //= \@ARGV;
field $perldoc : param //= Frame::App::Perldoc->new( argv => \@ARGV );
field $app : param : reader { $perldoc->to_app };

ADJUST : params (%param) {
    $self->adjust_param(
        \$argv,
        \%param,
        cb => sub ($val) {
            shift @$val
              if $$val[0] =~ /^--?$/;
            $val;
        },
    );
};

method run {
    $self->parse_options(@$argv);
    Plack::Runner::run( $self, $app );
}

method cli : common ($argv //= \@ARGV) {
    my $runner = $class->new( argv => $argv );

    unless ( caller [2] ) {
        $runner->run;

        error "$! ($?)" if $? != 0;
        exit $?;
    }

    $runner->app;
}

perldoc_pl->cli( \@ARGV );
