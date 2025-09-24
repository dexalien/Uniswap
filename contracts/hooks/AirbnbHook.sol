// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseHook} from "v4-periphery/src/utils/BaseHook.sol";
import {Hooks} from "v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "v4-core/src/types/PoolId.sol";

/// @notice v4 BaseHook that tags add/remove-liquidity ops via hookData.
/// hookData (add):    abi.encode(uint256 aptId, address payer, uint256 usdcAmount)
/// hookData (remove): abi.encode(uint256 aptId)
contract AirbnbHook is BaseHook {
    using PoolIdLibrary for PoolKey;

    mapping(PoolId => uint256) public beforeAddLiquidityCount;
    mapping(PoolId => uint256) public beforeRemoveLiquidityCount;

    event BeforeAddLiquidity(PoolId indexed poolId, uint256 indexed aptId, address indexed payer, uint256 amount);
    event BeforeRemoveLiquidity(PoolId indexed poolId, uint256 indexed aptId);

    constructor(IPoolManager _poolManager) BaseHook(_poolManager) {}

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: true,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: true,
            afterRemoveLiquidity: false,
            beforeSwap: false,
            afterSwap: false,
            beforeDonate: false,
            afterDonate: false,
            beforeAddLiquidityReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    function _beforeAddLiquidity(
        address,
        PoolKey calldata key,
        IPoolManager.ModifyLiquidityParams calldata,
        bytes calldata hookData
    ) internal override returns (bytes4) {
        beforeAddLiquidityCount[key.toId()]++;
        (uint256 aptId, address payer, uint256 amount) = abi.decode(hookData, (uint256, address, uint256));
        emit BeforeAddLiquidity(key.toId(), aptId, payer, amount);
        return BaseHook.beforeAddLiquidity.selector;
    }

    function _beforeRemoveLiquidity(
        address,
        PoolKey calldata key,
        IPoolManager.ModifyLiquidityParams calldata,
        bytes calldata hookData
    ) internal override returns (bytes4) {
        beforeRemoveLiquidityCount[key.toId()]++;
        (uint256 aptId) = abi.decode(hookData, (uint256));
        emit BeforeRemoveLiquidity(key.toId(), aptId);
        return BaseHook.beforeRemoveLiquidity.selector;
    }
}
