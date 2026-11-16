use Object::Pad ':experimental(:all)';

package Frame::App::Perldoc;

our $VERSION = '0.01_02';

class Frame::App::Perldoc : isa(Frame)
  : does(Frame::App::Perldoc::plenv) : does(Frame::App::Perldoc::PodPerldoc) :
  does(Frame::Base);

use utf8;
use v5.44;

use Const::Fast;
use Path::Try;
use IO::Handle::Common;
use Text::Xslate;
use List::Util qw'uniq any all';
use Syntax::Keyword::Defer;
use URI::Escape 'uri_escape';
use JSON::MaybeXS;
use Digest::SHA;
use Syntax::Keyword::Dynamically;

field $req;
field $uribase;

field $perllist : accessor = {};
field $modlist_ord         = [];
field $modlist : accessor  = {};
field $perllist_ord        = [];

field $cachedir;
field $xs : reader = Text::Xslate->new( path => './view' );

ADJUST : params (%param) {
    $cachedir = path(
        $param{cachedir} // $ENV{CACHEDIR}
          // '._' . ( __PACKAGE__ =~ s/::/-/rg ) . '-cache-' . epoch()
    );

    $cachedir->mkdir unless $cachedir->is_dir;

    # $self->load_cache if path("$cachedir/modlist.json");
};

# method to_app :override {
# }

method load_installed_perl {
    push @$perllist_ord, $self->plenv->versions;

    %$perllist = map {
        my ( $verstr, $text ) = ( $_ =~ /^[\s*]+([^\s]+)(\s.+)?$/g );
        $_ = $verstr;

        dynamically $ENV{PLENV_VERSION} = $verstr;

        $self->update_modlist( perlver => $verstr );

        ( $verstr => { prefix => $self->plenv->prefix } )
    } @$perllist_ord;
}

method render( $template, $data, %opt ) {
    my $currperl = $xs->render(
        $template,
        {
            uribase  => $uribase,
            modlist  => [ $modlist->@{@$modlist_ord} ],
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

    my $content = $self->app->render(
        'modlist.tx',
        {
            title => 'Module Index'
        }
    );

    $res->body($content);
    $res;
}

method perldoc_page( $tx, $name //= 'perl' ) {
    my $req = $tx->req;
    my $res = $req->new_response(200);

    my $modinfo = $self->update_module( $name, pod2html => 1 );
    $$modinfo{htmlstr} ||= $modinfo->{pod2html}{output_string}->$*;

    $res->status(200);

    my $body = $self->app->render(
        'module.tx',
        {
            %$modinfo, htmlstr => Text::Xslate::mark_raw( $$modinfo{htmlstr} )
        }
    );

    $res->body($body);
    $res;
}

method perl_index($tx) {
    $self->perldoc_page( $tx, 'perl' );
}

my class StaticSrv : isa(Plack::App::File) : does(Adjust::Params) {
    use v5.44;

    use Path::Try;
    use IO::Handle::Common;

    field $req  : reader;
    field $file : accessor //= undef;
    field $root : accessor //= path('./');

    ADJUST : params (%param) {
        $self->adjust_params(
            [ \$file, \$root ],
            \%param,
            cb => sub ($val) {
                path($val)->absolute if $val;
            }
        );
    };

    method get_path ($path) {
        fatal "Request field is not an instance of Plack::Request"
          unless blessed($req) && $req->isa('Plack::Request');

        my $res = $req->new_response;

        if ( $path->is_file ) {
            $res->status(200);
            $res->body( $path->openr_raw );
        }
        else {
            $res->status(404);
            $res->body('404 - File not found');
        }

        $res;
    }

    method map_path ($path_info) {
        if ($root) {
            if (
                my ($rel) =
                $path_info eq '/'
                ? '/'
                : ( $path_info =~ /^\/(.*)$/g )
              )
            {
                my $path =
                  path( ( $rel =~ /\/$/g ? 'index.html' : $rel ) )
                  ->relative($root);

                my $res = $self->get_path($path);
                dmsg $rel, $path, $res;
                return $res;
            }
        }
        else {
            return $self->get_path( $file->absolute ) if $file;
        }
    }

    method to_route {

        sub ( $c, $path //= $c->req->path_info, @arg ) {

            # dmsg $c->req->env, $path, \@arg;
            $req = $c->req;
            $self->get_path( $self->map_path($path) );

            # $self->call( $c->env, @arg );
        }
    }

    method call ( $env, @arg ) {
        $req = Plack::Request->new($env);
        $self->get_path( $self->map_path( $req->path_info ) );
        Plack::App::File::call( $self, $env, @arg );
    }
};

method startup {
    my $r   = $self->routes;
    my $app = $self->app;

    $r->get( '/s/:path' => StaticSrv->new( root => './static' )->to_route );
    $r->get(
        '/s/bulma.min.css' => sub ( $c, @arg ) {
            const my $static =>
              StaticSrv->new( file => './inc/bulma/css/bulma.min.css' );

            my $res = $c->req->new_response;
            $res->status(200);
            $res->body( $static->file->openr_raw );
            $res;
        }
    );

    $r->get(
        'favicon.ico' => sub ( $c, @arg ) {
            const my $static =>
              StaticSrv->new( file => './static/favicon.ico' );

            my $res = $c->req->new_response;
            $res->status(200);
            $res->body( $static->file->openr_raw );
            $res;
        }
    );

    my %perlver_route = ();

    foreach my ( $ver, $info ) ( $perllist->%{@$perllist_ord} ) {
        $perlver_route{$ver} = $r->under(
            '/$ver',
            sub ( $c, @arg ) {
                dynamically $ENV{PLENV_VERSION} = $ver;
            }
        );
    }

    my $doc = $r->under(
        '/' => sub ( $self, @arg ) {
            $uribase = $self->req->script_name;
            return $app->perl_index($self) if $self->req->path_info eq '/';

            1;
        }
    );

    $doc->get(
        '/modlist' => sub ($self) {
            $app->modlist_page($self);
        }
    );

    $doc->get(
        '/:name' => sub ( $self, $name //= 'perl' ) {
            my $res = $app->perldoc_page( $self, $name );

            # if($res->status == 200) {
            #     $doc->get("/$name"
            # }

            $res || $self->render_404;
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
