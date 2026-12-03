use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc::Perl;

class Frame::App::Perldoc::Perl : does(Frame::App::Perldoc::Base) :
does(Frame::App::Perldoc::plenv);

use utf8;
use v5.44;

use Path::Try;
use Syntax::Keyword::Dynamically;
use Const::Fast;
use IO::Handle::Common;
use Sublike::Extended;
use List::Util qw'any first';

const our @modfield => qw'module package distname dist path';
const our $modname_sep => qr/\-|::|\//;
const our $modname_ptn => qr/([a-z0-9]+)($modname_sep)?$/i;

field $version : reader : param;
field $realver { $self->realver };
field $prefix : reader { ( $self->plenv($version)->prefix )[0] }
field $podlist : reader { Frame::App::Perldoc::Perl->hash( order => 1 ) };
field $modlist : reader {
    Frame::App::Perldoc::Perl->hash( order => 1 )
}    #{ $self->update_modlist };
field $binlist : reader { Frame::App::Perldoc::Perl->hash( order => 1 ) };
field $plenv_version_text : param;
field $uri_version : param : reader = 0;

ADJUST {

    $self->update_podlist;
    $self->update_modlist;
    # $self->update_binlist;

    dmsg $version, $realver, $prefix;
}

method $plenv ( $version //= $self->version, @arg ) {
    $self->plenv( $version, @arg );
}

method realver {
    my @out = $self->$plenv->exec(qw'perl -V');
    ( $out[0] =~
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

    use subs qw'author_url uri';

    field $info     : reader;
    field $path     : reader;
    field $package  : reader;
    field $distname : reader;
    field $author : reader //= 'UNKNOWN';
    field $meta     : reader = {};
    field $reverse_depends : reader = int rand(500);
    # field $depends         : reader = int rand(50);
    field $contains        : reader = int rand(30);
    field $provides        : reader = int rand( $contains + 1 );
    field $votes           : reader = int rand(500);
    field $perl : param : reader;

    field $html : reader = "";
    field $htmldigest : reader;

    ADJUST : params (%param) {
        if ( my $module = first { $_ } @param{qw'module package distname'} ) {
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
        elsif ( $param{path} ) {
            my $_path = Path::Tiny::path( $param{path} )->absolute;
            $info = Module::Info->new_from_file($_path);
            $path = $_path;
        }

            # foreach my $mod () {

            # }
    };

    method version { $info->version }

    method depends {
        state $depends //= {
            $info->modules_required,
            map { ( $_ => $self->perl->module( package => $_ ) ) }
              $info->modules_used
        };
    }

    method author_path {
        my @part =
          ( $author =~ /^((([a-z0-9_]{1})[a-z0-9_]{1})[a-z0-9_]+)$/ig );
        join '/', reverse @part;
    }

    method author_uri {

    }

    *author_url = *author_uri;

    method name {
        first { $_ } $package, ( $path ? $path->basename : undef ), $distname;
    }

    method url {
        dmsg $self->perl->version, $self->perl->uri_version;
        ( $self->perl->uri_version ? '/' . $self->perl->version : '' ) . '/pod/'
          . uri_escape_utf8( $self->name );
    }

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

method module (%in) {
    fatal "Must pass one of the following named arguments: " . join ', ',
      @modfield
      unless any { $_ } %in{@modfield};

    my $module = 
      PerlModule->new( perl => $self, map { ( $_ => $in{$_} ) } grep { $in{$_} } @modfield,
        perl => $self );

    $module;
}

method _module ($in) {
    my @res;

    foreach my $field (@modfield) {
        if ( my $module = $self->module( perl => $self, $field => $in ) ) {
            push @res, $module;
        }
    }

    @res;
}

method pod ($name) {
    my @res;

    foreach my $found (
        grep { $_->path && -T $_->path }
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
        push @res, $found;
    }

    @res;
}

method update_binlist (%opt) {
    $self->updlist(
        [ grep { !/5\.[0-9]{2}\.[0-9]$/ } path("$prefix/bin")->children ],
        'path', $binlist );
}

method update_modlist (%opt) {
    foreach my $updated (
        $self->updlist(
            [ $self->$plenv($version)->list_modules ],
            'package', $modlist
        )
      )
    {
        my $info = $updated->info;
        if (   blessed $info
            && $info->isa('Module::Info')
            && scalar $info->packages_inside )
        {
            dmsg $info, [ $info->packages_inside ];
            $self->updlist( [ $info->packages_inside ],
                'package', $modlist );
        }
    }
}

method update_podlist (%opt) {
    $self->updlist( [ path("$prefix/lib/perl5/$realver/pod")->children ],
        'path', $podlist );
}

# method updated ($module) {
#     my $cache = $modlist->get( $module->name );

#      dmsg $module, $cache;

#     $module->info->version
#       && $cache->info->version
#       && ( $module->info->version ne $cache->info->version ) ? 0 : 1;
# }

method updlist ( $in, $key, $dest, %opt ) {
dmsg $self->version;
    my @updated = $dest->set(
        map  { ( $_->name => $_ ) }
        grep { $_ && !$modlist->get( $_->name ) }
        map  { $self->module( $key => $_ ) } @$in
    );
}
