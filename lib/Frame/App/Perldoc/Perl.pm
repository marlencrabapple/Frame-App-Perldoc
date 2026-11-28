use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Perl;

class Frame::App::Perldoc::Perl : does(Frame::App::Perldoc::Base) :
  does(Frame::App::Perldoc::plenv) : does(Frame::App::Perldoc::PodPerldoc);

use utf8;
use v5.44;

use Path::Try;
use Syntax::Keyword::Dynamically;
use Const::Fast;
use IO::Handle::Common;
use Sublike::Extended;
use List::Util qw'any first';

const our $modname_sep => qr/\-|::|\//;
const our $modname_ptn => qr/([a-z0-9]+)($modname_sep)?$/i;

field $version : reader : param;
field $realver { $self->realver };

# field $realversion :reader = ($version =~ //g)
field $prefix : reader { ( $self->plenv($version)->prefix )[0] }
field $podlist : reader { Frame::App::Perldoc::Perl->hash( order => 1 ) };
field $modlist : reader {
    Frame::App::Perldoc::Perl->hash( order => 1 )
}    #{ $self->update_modlist };
field $binlist : reader { Frame::App::Perldoc::Perl->hash( order => 1 ) };

# field $app;

ADJUST {
    # dynamically $ENV{PERL_VERSION} = $version;

    # dmsg $self->app;
    # $prefix = $self->plenv->prefix;
    $self->update_podlist;
    $self->update_modlist;
    $self->update_binlist;

    dmsg $version, $realver, $prefix;
}

method realver {
    my @out = $self->plenv->exec(qw'perl -V');
    return ( $out[0] =~
s/^.+revision ([0-9]+) version ([0-9]+) subversion ([0-9]+).+$/$1.$2.$3/gr
    );

}

my class PerlModule : does(Frame::App::Perldoc::Base) {
    use utf8;
    use v5.44;

    use Module::Path qw'module_path';
    use Module::Info;
    use Path::Tiny qw'';
    use Syntax::Keyword::Dynamically;
    use List::Util qw'first all';
    use IO::Handle::Common;
    use Pod::Simple::HTML::Bulma;
    use URI::Escape 'uri_escape_utf8';

    # Don't duplicate much package info, only what we use to identify it

    field $info     : reader;
    field $path     : reader;
    field $package  : reader;
    field $distname : reader;
    field $meta     : reader = {};

    field $html : reader = "";
    field $htmldigest : reader;

    ADJUST : params (%param) {
        if ( $param{path} ) {
            my $_path = Path::Tiny::path( $param{path} )->absolute;
            $info = Module::Info->new_from_file($_path);
            $path = $_path;
        }
    };

    ADJUST : params (%param) {
        if ( my $module = first { $_ } @param{qw'module package dist'} ) {
            my @parts = split /$modname_sep/, $module;

            if ( all { $_ =~ $modname_ptn } (@parts) ) {
                $distname = join '-',  @parts;
                $package  = join '::', @parts;

                if ( my $_path = module_path($package) ) {
                    $path = Path::Tiny::path($_path)->absolute;
                }

                $info = Module::Info->new_from_module($package);

                if ($info) {
                    $path //= $info->file;
                }

            }
        }
    };

    method name {
        first { $_ } $package, ( $path ? $path->basename : undef ), $distname;
    }

    method url {
        '/pod/' . uri_escape_utf8( $self->name );
    }

    use subs 'uri';
    *uri = *url;

    method pod_html(%opt) {
        my %html = ( content => "" );
        my $psx  = Pod::Simple::HTML::Bulma->new;

        $psx->output_string( \$html{content} );

        # $psx->html_doctype('<!doctype html>');
        $psx->html_charset( $opt{charset} );
        $psx->anchor_items;
        $psx->backlink;
        $psx->perldoc_url_prefix( $opt{url_prefix} // "/pod/" );

        $psx->html_header("");
        $psx->html_footer("");

        # $psx->index( $opt{index}                     // 1 );
        $psx->complain_stderr( $opt{complain_stderr} // 1 );
        $psx->parse_file( $path->openr_raw );

        $html{toc} = $psx->build_index( $psx->{to_index} );

        foreach my $meth (
            qw'get_author get_authors get_description get_short_title get_title get_title_short get_token get_version'
          )
        {
            my ($field) = ( $meth =~ s/get_//rg );
            $$meta{$field} = $psx->$meth if $psx->can($meth);
        }

        return \%html;
    }

};

const our @modfield => qw'module package dist path';

extended method module (%in) {

    fatal "Must pass one of the following named arguments: " . join ', ',
      @modfield
      unless any { $_ } %in{@modfield};

    my ( $key, $value ) = map { ( $_ => $in{$_} ) } grep { $in{$_} } @modfield;

    my $module = PerlModule->new( $key => $value, perl => $self );

    # $module->app( $self->app );
    # dmsg $module if $in{package};

    $module;
}

method _module ($in) {

    #   if ( !scalar @$found ) {
    my @res;

    foreach my $field (@modfield) {
        if ( my $module = $self->module( $field => $in ) ) {
            push @res, $module;
        }
    }

    # }

    @res;
}

method pod ($name) {
    my @res;

    # foreach my $field (@modfield) {
    #     if ( my $module = $self->module( $field => $name ) ) {
    #         push @res, $module;
    #     }
    # }

    # }

    foreach my $found (
        grep { dmsg $_; $_->path && -T $_->path }
        map {
                $_->isa('Frame::App::Perldoc::Perl::__LEXCLASS__/PerlModule')
              ? $_
              : $_->get($name)
        }
        grep {
                 $_->isa('Frame::App::Perldoc::Perl::__LEXCLASS__/PerlModule')
              || $_->get($name)
        } $podlist,
        $modlist, $binlist,
        $self->_module($name)
      )
    {
        dmsg $_;
        push @res, $found;
    }

    @res;
}

method update_binlist (%opt) {
    $self->updlist(
        [
            # map { $self->plenv->which( path($_)->basename ) }
            #   $self->plenv->shims
            grep { !/5\.[0-9]{2}\.[0-9]$/ } path("$prefix/bin")->children
        ],
        'path',
        $binlist
    );
}

method update_modlist (%opt) {
    $self->updlist( [ $self->plenv($version)->list_modules ],
        'package', $modlist );

    # dmsg $modlist;
}

method update_podlist (%opt) {
    $self->updlist( [ path("$prefix/lib/perl5/$realver/pod")->children ],
        'path', $podlist );

    # dmsg $podlist;
}

method updlist ( $in, $key, $dest, %opt ) {

    # dmsg($in);

    # if ( $dest->empty ) {
    my @updated = $dest->set(

        map  { ( $_->name => $_ ) }
        grep { $_ }
        map  { $self->module( $key => $_ ) }
          @$in

    );
}

# method installed_perl : common {
#     my @perl_ord = ( $class->plenv->versions );
#     %$perllist = map {
#         my ( $verstr, $text ) = ( $_ =~ /^[\s*]+([^\s]+)(\s.+)?$/g );
#         $_ = $verstr;
#         ( $verstr => { prefix => $self->plenv->prefix } )
#     } @perl_ord;
# }
