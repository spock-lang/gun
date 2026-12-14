-module(gun_pool_dst_pending_leak_eunit).
-include_lib("eunit/include/eunit.hrl").

pending_streams_cleared_on_gun_down_test() ->
    Tid = ets:new(gun_pooled_conns_repro, [ordered_set, public]),
    try
        ConnPid = self(),
        %% Construct gun_pool #state{} with 1 HTTP/1.1 connection up and operational
        State0 = {state, "127.0.0.1", 8080, #{size => 1}, Tid, #{ConnPid => {up, http, #{}}}, #{}, []},
        %% 1. Connection disconnects on the wire and gun_pool_events_h:disconnect/2 deletes Tid row
        _EvState = gun_pool_events_h:disconnect(#{reason => closed}, #{table => Tid}),
        ?assertEqual([], ets:lookup(Tid, ConnPid)),
        %% 2. Before gun_pool processes {gun_down, ...}, a checkout(ReserveStream=true) runs
        %%    and re-inserts {ConnPid, 0, 1} into Tid!
        {keep_state_and_data, {reply, _, {ConnPid, #{}}}} =
            gun_pool:operational({call, {self(), make_ref()}}, {checkout, #{}, true}, State0),
        ?assertEqual([{ConnPid, 0, 1}], ets:lookup(Tid, ConnPid)),
        %% 3. Now gun_pool processes {gun_down, ConnPid, http, closed, []}
        {next_state, degraded, State1} =
            gun_pool:operational(info, {gun_down, ConnPid, http, closed, []}, State0),
        %% 4. Connection reconnects ({gun_up, ConnPid, http})
        {next_state, operational, State2, _} =
            gun_pool:degraded(info, {gun_up, ConnPid, http}, State1),
        %% 5. Pool MUST have capacity for a new HTTP/1.1 request after reconnection!
        %%    Without deleting Tid on gun_down, stale PendingStreams=1 permanently exhausts the conn.
        {keep_state_and_data, {reply, _, Reply}} =
            gun_pool:operational({call, {self(), make_ref()}}, {checkout, #{}, true}, State2),
        ?assertMatch({ConnPid, #{}}, Reply)
    after
        ets:delete(Tid)
    end.
