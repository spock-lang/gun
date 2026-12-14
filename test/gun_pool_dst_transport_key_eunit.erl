-module(gun_pool_dst_transport_key_eunit).
-include_lib("eunit/include/eunit.hrl").

custom_transport_in_conn_opts_matches_stop_pool_and_lookup_test() ->
    {ok, _} = application:ensure_all_started(gun),
    Scope = make_ref(),
    %% Port 443 defaults to tls, but we explicitly configure tcp in conn_opts (per gun_pool:opts()).
    %% Expected authority for tcp:443 is <<"127.0.0.1:443">> (not <<"127.0.0.1">>).
    {ok, ManagerPid} = gun_pool:start_pool("127.0.0.1", 443, #{
        size => 0,
        scope => Scope,
        conn_opts => #{transport => tcp}
    }),
    try
        ?assertMatch({degraded, _}, gun_pool:info(<<"127.0.0.1:443">>, Scope)),
        ?assertEqual(ok, gun_pool:stop_pool("127.0.0.1", 443, #{scope => Scope, transport => tcp}))
    after
        try supervisor:terminate_child(gun_pools_sup, ManagerPid) catch _:_ -> ok end
    end.
