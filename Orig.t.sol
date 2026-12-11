// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "../src/TourPackageEscrow.sol";
import "../src/TourEscrow.sol";
import "../src/SmartReservation.sol";
import "../src/TraceabilityTransaction.sol";
interface Vm { function prank(address) external; function deal(address,uint256) external; function expectRevert(bytes calldata) external; function startPrank(address) external; function stopPrank() external;}
contract Merchant { receive() external payable {} }
contract ReMerchant { TourPackageEscrow e; uint n; constructor(TourPackageEscrow _e){e=_e;} receive() external payable { if(n<1){n++; try e.completeActivity(0) {} catch {} } } }
contract OrigTest {
  Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
  event log_named_uint(string k, uint v);
  event log_named_string(string k, string v);
  address tourist = address(0xA11CE); address attacker = address(0xBAD);
  function _pkg(address m0) internal returns (TourPackageEscrow e, address[] memory ms){
    e = new TourPackageEscrow(); ms = new address[](3); uint[] memory a = new uint[](3);
    ms[0]=m0; ms[1]=address(new Merchant()); ms[2]=address(new Merchant()); a[0]=a[1]=a[2]=0.03 ether;
    vm.deal(address(this),1 ether); e.setPackage{value:0.09 ether}(ms,a,tourist);
  }
  // A. MyTourEscrow asli: dapatkah dijalankan?
  function test_A_MyTourEscrow_notExecutable() public {
    MyTourEscrow m = new MyTourEscrow();
    emit log_named_uint("maxServices", m.maxServices());
    emit log_named_uint("tourist==0", m.tourist()==address(0)?1:0);
    vm.expectRevert(bytes("Invalid service index")); m.triggerEvent(0);
    (bool ok,) = address(m).call{value:0}(""); emit log_named_uint("receive_ok", ok?1:0);
  }
  // B. replay / penyelesaian ganda pada TourPackageEscrow asli
  function test_B_replay_blocked() public {
    (TourPackageEscrow e,) = _pkg(address(new Merchant()));
    vm.prank(tourist); e.completeActivity(0);
    vm.prank(tourist); vm.expectRevert(bytes("Already completed")); e.completeActivity(0);
  }
  // C. pemanggil tanpa otorisasi
  function test_C_unauthorized_blocked() public {
    (TourPackageEscrow e,) = _pkg(address(new Merchant()));
    vm.prank(attacker); vm.expectRevert(bytes("Only tourist can trigger")); e.completeActivity(0);
  }
  // D. reentrancy merchant
  function test_D_reentrancy_blocked() public {
    TourPackageEscrow e = new TourPackageEscrow(); ReMerchant r = new ReMerchant(e);
    address[] memory ms=new address[](2); uint[] memory a=new uint[](2); ms[0]=address(r); ms[1]=address(new Merchant()); a[0]=a[1]=0.03 ether;
    vm.deal(address(this),1 ether); e.setPackage{value:0.06 ether}(ms,a,tourist);
    vm.prank(tourist); e.completeActivity(0);
    emit log_named_uint("merchant_balance_wei", address(r).balance);
    emit log_named_uint("escrow_left_wei", address(e).balance);
  }
  // E. wisatawan menarik seluruh deposit sebelum layanan selesai
  function test_E_tourist_rug() public {
    (TourPackageEscrow e, address[] memory ms) = _pkg(address(new Merchant()));
    vm.prank(tourist); e.finalizeJourney();
    emit log_named_uint("tourist_got_wei", tourist.balance);
    emit log_named_uint("merchant0_wei", ms[0].balance);
    vm.prank(tourist); vm.expectRevert(bytes("Failed to send")); e.completeActivity(0);
  }
  // F. siapa saja dapat inisialisasi paket (front-run)
  function test_F_anyone_setPackage() public {
    TourPackageEscrow e = new TourPackageEscrow();
    address[] memory ms=new address[](1); uint[] memory a=new uint[](1); ms[0]=attacker; a[0]=1;
    vm.deal(attacker,1 ether); vm.prank(attacker); e.setPackage{value:1}(ms,a,attacker);
    emit log_named_uint("initialized_by_nonowner", e.initialized()?1:0);
  }
  // G. alokasi melebihi deposit
  function test_G_overallocation() public {
    TourPackageEscrow e = new TourPackageEscrow();
    address[] memory ms=new address[](2); uint[] memory a=new uint[](2); ms[0]=address(new Merchant()); ms[1]=address(new Merchant()); a[0]=a[1]=0.05 ether;
    vm.deal(address(this),1 ether); e.setPackage{value:0.06 ether}(ms,a,tourist);
    vm.prank(tourist); e.completeActivity(0);
    vm.prank(tourist); vm.expectRevert(bytes("Failed to send")); e.completeActivity(1);
  }
  // H. siapa saja dapat menulis jejak dan reservasi
  function test_H_open_write() public {
    TraceabilityTransaction t = new TraceabilityTransaction(); SmartReservation s = new SmartReservation();
    vm.prank(attacker); t.recordTransaction("PAYMENT","HOTEL-X",999 ether,"fake");
    vm.prank(attacker); s.makeReservation("BK-1","x","2026-12-19","Hotel");
    vm.prank(tourist); vm.expectRevert(bytes("Booking ID already exists")); s.makeReservation("BK-1","Budi","2026-12-19","Hotel Aryaduta");
    emit log_named_uint("trace_count", t.transactionCount());
  }
}
