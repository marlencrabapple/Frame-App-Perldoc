use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Base;
role Frame::App::Perldoc::Base : does(Frame::Util) : does(Frame::Base);

use utf8;
use v5.44;

use Path::Try;
use IO::Handle::Common;
use IPC::Nosh;
use PadWalker;
use Const::Fast;
use Sublike::Extended;

use vars qw'@EXPORT';

@EXPORT = qw'refstr epoch dmsg hash';

# field $app : reader : param { $self };

APPLY($class_mop) {
    Frame::Base->apply($class_mop)
};

ADJUST {
    # $self->app($self);
    $self->import;
};

*refstr = *Frame::Base::refstr;

my class Hash {
    use v5.44;
    use IO::Handle::Common;
    field $keys_ord = [];
    field $data     = {};

    field $order : param //= 1;

    ADJUST : params (%kv) {
        $self->set(%kv);
    };

    method empty { scalar keys %$data ? builtin::true : builtin::false }

    method set (%kv) {

        # dmsg( \%kv );
        my @updated;
        foreach my ( $k, $v ) (%kv) {
            push @$keys_ord, $k if $order;
            push @updated,   $k if exists $$data{$k};
            $$data{$k} = $v;
        }
        @updated;
    }

    method get (@k) { ( $data->@{@k} ) }

    method kv {
        $order ? $data->%{@$keys_ord} : %$data;
    }

    method k {
        $order ? @$keys_ord : keys %$data;
    }

    method v {
        $order ? $data->@{@$keys_ord} : values %$data;
    }
};

use experimental 'signatures';
no warnings 'experimental::signature_named_parameters';

extended method hash : common ( : $order //= 1, %param ) {
    Hash->new(%param);
}

sub sigil ( $varref, : $up = 1, : $name, %opt ) {
    $name //= var_name( $up + 1, $varref );
    const my $sigil => qr/^[\$\@\%\&\*]{1}/;

    # ( $name, ( $name =~ s/$sigil//rg ) );
    ( $name =~ /($sigil)(.+)$/g );
}

method lexical : common ($up //= 1, @name) {
    my %lexical;
    foreach my ( $k, $v ) ( PadWalker::peek_my($up)->%* ) {

        # /        dmsg( $k, $v );

        my ( $sig, $name ) = ( sigil( $v, name => $k, up => $up ) );

        # next if none { $name eq $_ } @name;
        # #
        # # dmsg $sig, $name, $v;
        ( $lexical{$name} ) =
          refstr($v) eq 'REF' ? ( eval qq'$sig\{\$v\}' ) : $v;

        # dmsg $lexical{$name};
    }
    \%lexical;
}

extended method filter_path : common ($ptn, :$bool = builtin::false) {
    const my $pathsep_re => qr/:/;

    join ':', grep { $_ =~ $ptn == $bool } split /$pathsep_re/, $ENV{PATH};
}
