-module(gun_pool_dst_setup_down_crash_eunit).
-include_lib("eunit/include/eunit.hrl").

gun_down_during_setup_does_not_crash_pool_test() ->
    Tid = ets:new(gun_pooled_conns_repro2, [ordered_set, public]),
    try
        ConnPid = self(),
        SetupFun = fun
            (_Pid, {gun_up, _, http}, undefined) -> {setup, waiting_ws_upgrade};
            (_Pid, {gun_upgrade, _, Ref, _, _}, waiting_ws_upgrade) -> {up, ws, #{ws => Ref}}
        end,
        Opts = #{size => 1, setup_fun => {SetupFun, undefined}},
        State0 = {state, "127.0.0.1", 8080, Opts, Tid, #{ConnPid => down}, #{}, []},
        %% Connection comes up -> enters {setup, waiting_ws_upgrade}
        {keep_state, State1} = gun_pool:degraded(info, {gun_up, ConnPid, http}, State0),
        %% Server closes connection before upgrade completes -> {gun_down, ...}
        %% Upstream crashes with error:{badmatch, {setup, waiting_ws_upgrade}}!
        {next_state, degraded, State2} =
            gun_pool:degraded(info, {gun_down, ConnPid, http, closed, []}, State1),
        Conns2 = element(6, State2),
        ?assertEqual(down, maps:get(ConnPid, Conns2))
    after
        ets:delete(Tid)
    end.
