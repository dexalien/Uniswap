// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract HookDeployer {
    event Deployed(address addr, bytes32 salt);

    function deploy(bytes32 salt, bytes memory bytecode) external payable returns (address addr) {
        assembly {
            addr := create2(callvalue(), add(bytecode, 0x20), mload(bytecode), salt)
        }
        require(addr != address(0), "CREATE2 failed");
        emit Deployed(addr, salt);
    }

    function compute(bytes32 salt, bytes32 initCodeHash) external view returns (address) {
        return address(uint160(uint(keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, initCodeHash)))));
    }
}
