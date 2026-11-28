use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::plenv;
role Frame::App::Perldoc::plenv : does(Frame::App::Perldoc::Base);

use utf8;
use v5.44;

use Const::Fast;
use Sublike::Extended;
use IO::Handle::Common;

field $plenv = {};

my class plenv : does(Frame::App::Perldoc::Base) {
    use v5.44;

    use Const::Fast;
    use IPC::Nosh;
    use IO::Handle::Common;
    use List::Util 'any';
    use Syntax::Keyword::Dynamically;

    use vars qw'@commands';

    # field $debug : param : reader = $ENV{DEBUG} // 0;
    field $version : param : reader //= $ENV{PLENV_VERSION};
    field $path : param : reader { $self->pathfix };

    BEGIN {
        my $run = run(
            [qw'plenv commands'],
            out => sub ( $line, %opt ) {

                # const my $dev_null = IO::Handle->
                # error join " ", @opt{cmd} . ": $line"
                # ...;
            },
            autochomp => 1
        );
        const our @commands => ( $run->out->lines_utf8 );
    }

    field $commands = \@commands;

    sub AUTOLOAD ( $self, @arg ) {
        our $AUTOLOAD;

        my ( $class, $meth ) = ( $AUTOLOAD =~ /^(.*)::(.+)$/ );
        my $cmd = ( $meth =~ s/_/-/gr );

        if ( any { $cmd eq $_ } @commands ) {
            dynamically $ENV{PLENV_VERSION} = $self->version;

            dynamically $ENV{PATH} = $self->path;

            my @cmd    = ( 'plenv', $cmd, @arg );
            my $cmdstr = join ' ', @cmd;

            my $run = run(
                \@cmd,
                out => sub ( $line, @ ) {
                    info("$cmdstr: $line [STDOUT]") if $self->debug == 2;
                },
                err => sub ( $line, @ ) {
                    error("$cmdstr: $line [STDERR]") if $self->debug == 2;
                },
                autochomp => 1
            );

            # if ( $self->version eq '5.44.0' && $cmd eq 'list-modules' ) {
            #     dmsg $run;
            # }

            return $run->out->lines_utf8;
        }
        elsif ( builtin::blessed $self
            && $self->isa('Frame::App::Perldoc::plenv::__LEXCLASS__/plenv')
            && $self->can($meth) )
        {
            # dmsg $self, $class, $meth, $cmd;
            return $self->$meth;
        }

        # else {
        #     # dmsg $self, $class, $meth, $cmd;
        #     ...;
        # }

        return undef;

    }

    method pathfix ( $version //= $self->version ) {
        if ( $version eq 'system' ) {
            const my $plenv_re => qr/plenv/;
            return __CLASS__->filter_path($plenv_re);
        }
        else { return $ENV{PATH} }
    }
};

method plenv( $version //= $ENV{PLENV_VERSION}, @arg ) {
    $$plenv{$version} //= plenv->new( version => $version, @arg );
    $$plenv{$version};
}

