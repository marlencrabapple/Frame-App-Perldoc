use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc;

our $VERSION = '0.01_02';

class Frame::App::Perldoc : isa(Frame) : does(Frame::Base) :
  does(Frame::App::Perldoc::plenv) : does(Frame::Config);

use utf8;
use v5.44;

use Const::Fast;
use Path::Try;
use IO::Handle::Common;
use Text::Xslate;
use List::Util qw'uniq any all';
use Syntax::Keyword::Defer;

use JSON::MaybeXS;
use Digest::SHA;
use Syntax::Keyword::Dynamically;

use Frame::App::Perldoc::Perl;

# use WWW::srvpath;
# use Plack::App::File;

field $req;
field $uribase;

field $perllist_ord : reader   = [];
field $perllist     : accessor = {};

field $perl { $self->perl( $$perllist_ord[0] ) };

field $cachedir;

const our $xs => Text::Xslate->new( path => './view' );

ADJUST : params (%param) {
    $cachedir = path(
            $param{cachedir} // $ENV{CACHEDIR} // '._'
          . ( __PACKAGE__ =~ s/::/-/rg )
          . '-cache-'
          . Frame::Base::epoch()
    );

    $cachedir->mkdir unless $cachedir->is_dir;
    $self->load_installed_perl;

    # $self->load_cache if path("$cachedir/modlist.json");
};

method perl ( $ver //= $$perllist_ord[0] ) {

    # dmsg $self, $ver, $$perllist{$ver};
    $perl = $$perllist{$ver};
    $perl;
}

method load_installed_perl {
    push @$perllist_ord, reverse $self->plenv->versions;

    %$perllist = map {
        my ( $verstr, $text ) = ( $_ =~ /^[\s*]+([^\s]+)(\s.+)?$/g );
        $_ = $verstr;

        # dynamically $ENV{PLENV_VERSION} = $verstr;
        my $perl =
          Frame::App::Perldoc::Perl->new( version => $verstr, app => $self );

        ( $verstr => $perl )
    } @$perllist_ord;
}

method render( $template, $data, %opt ) {
    my $currperl = $xs->render(
        $template,
        {
            uribase  => $uribase,
            currperl =>
              { $ENV{PLENV_VERSION} => $$perllist{ $ENV{PLENV_VERSION} } },
            perllist => { $perllist->%{@$perllist_ord} },
            %$data
        }
    );
}

method req {
    $req || fatal "Transaction life cycle not yet started.";
}

method modlist_page ($tx) {
    my $res = $tx->req->new_response(200);

    dmsg $perllist_ord
      ;   #map { $perl->$_ } qw'version realver prefix podlist modlist binlist';
    my $content = $self->app->render(
        'modlist.tx',
        {
            title   => 'Module Index',
            modlist => [ $self->perl->modlist->v ]
        }
    );

    $res->body($content);
    $res;
}

method perldoc_page( $c, $name //= 'perl' ) {
    my $req = $c->req;
    my $res = $req->new_response(200);

    my ($module) = $self->perl->pod($name);
    return $c->render_404 unless $module;
    dmsg $module;
    my $html = $module->pod_html( charset => $self->charset );

    # This isn't working when outside of render...
    # Text::Xslate::mark_raw( $$html{content} );

    $res->status(200);
    $res->content_type( 'text/html; charset=' . $self->charset . ';' );

    my $body = $self->app->render(
        'module.tx',
        {
            # $modinfo
            $module->info->%*,
            $module->meta->%*,
            html => {
                content => Text::Xslate::mark_raw( $$html{content} ),
                toc     => Text::Xslate::mark_raw( $$html{toc} )
            }
        }
    );

    $res->body($body);
    $res;
}

method perl_index($tx) {
    $self->perldoc_page( $tx, 'perl' );
}

method startup {
    my $r   = $self->routes;
    my $app = $self->app;

    my %perlver_route = ();

    foreach my ( $ver, $info ) ( $perllist->%{@$perllist_ord} ) {
        $perlver_route{$ver} = $r->under(
            '/$ver',
            sub ( $c, @arg ) {
                1;
            }
        );

        # dmsg $ver, $info;
    }

    my $pod = $r->under(
        '/pod',
        sub ( $self, @arg ) {
            $uribase = $self->req->script_name;

            # dmsg $self, \@arg, $uribase;
            $self->req->path_info eq '/pod/' ? $app->perl_index($self) : 1;
        }
    );

    $r->get(
        '/' => sub ($c) {
            my $res = $app->perl_index($c);
        }
    );

    $pod->get(
        '/:name' => sub ( $self, $name //= 'perl' ) {
            my $res = $app->perldoc_page( $self, $name );
            $res || $self->render_404;
        }
    );

    $r->get(
        '/modlist' => sub ($self) {
            $app->modlist_page($self);
        }
    );

    # my $static = $r->under(
    #     '/s',
    #     sub {
    #         # dmsg \@_;
    #         1;
    #     }
    # );

    # $static->get(
    #     '/:path',
    #     sub ( $c, $path ) {
    #         my $res = $c->req->new_response(200);
    #         $res->body( path("./share/static/$path")->openr_raw );

    #         # dmsg( $self, $c, $path, $res );
    #         $res;
    #     }
    # );

    $r->get(
        '/favicon.ico',
        sub ($c) {
            my $res = $c->req->new_response(200);
            $res->body( path('./share/static/favicon.ico')->openr_raw );

            # dmsg( $self, $c, $res );
            $res;
        }
    );

    $r->get(
        '/s/bulma.min.css',
        sub ($c) {
            my $res = $c->req->new_response(200);
            $res->body( path('./inc/bulma/css/bulma.min.css')->openr_raw );
            $res;
        }
    );

    $r->get(
        '/s/:path',
        sub ( $c, $path ) {
            my $res = $c->req->new_response(200);

            $res->body(
                (
                    path(
                        $path eq 'bulma.min.css'
                        ? './inc/bulma/css/bulma.min.css'
                        : "./share/static/$path"
                    )->openr_raw
                )
            );
            $res;
        }
    );

    $self;
}

=encoding utf-8

=head1 NAME

Frame::App::Perldoc - Blah blah blah

=head1 SYNOPSIS

  use Frame::App::Perldoc;

=head1 DESCRIPTION

Frame::App::Perldoc is

=head1 AUTHOR

Ian P Bradley E<lt>ian@pennyfoss.orgE<gt>

=head1 COPYRIGHT

Copyright 2026- Ian P Bradley

=head1 LICENSE

This library is free software; you can redistribute it and/or modify
it under the same terms as Perl itself.

=head1 SEE ALSO

=cut
